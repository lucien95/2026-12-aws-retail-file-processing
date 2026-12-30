locals {
  prefix       = "lab-${local.lab.slug}"
  input_bucket = "${local.prefix}-${var.aws_account_id}-${var.aws_region}"
  worker_name  = "${local.prefix}-worker"
}

resource "aws_s3_bucket" "input" {
  bucket        = local.input_bucket
  force_destroy = true # Synthetic lab-only data; approved teardown must remove versions.
}
resource "aws_s3_bucket_public_access_block" "input" {
  bucket                  = aws_s3_bucket.input.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
resource "aws_s3_bucket_ownership_controls" "input" {
  bucket = aws_s3_bucket.input.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}
resource "aws_s3_bucket_versioning" "input" {
  bucket = aws_s3_bucket.input.id
  versioning_configuration {
    status = "Enabled"
  }
}
resource "aws_s3_bucket_lifecycle_configuration" "input" {
  bucket = aws_s3_bucket.input.id
  rule {
    id     = "abort-incomplete-uploads"
    status = "Enabled"
    filter {}
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
  depends_on = [aws_s3_bucket_versioning.input]
}
resource "aws_kms_key" "input" {
  description             = "Customer-managed key for this lab's retail input bucket"
  enable_key_rotation     = true
  deletion_window_in_days = 7

  # Standard same-account IAM delegation. The worker receives only scoped Decrypt.
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "EnableAccountIAMDelegation"
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::${var.aws_account_id}:root" }
      Action    = "kms:*"
      Resource  = "*"
    }]
  })
}

resource "aws_s3_bucket_server_side_encryption_configuration" "input" {
  bucket = aws_s3_bucket.input.id
  rule {
    bucket_key_enabled = true
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.input.arn
    }
  }
}
resource "aws_s3_bucket_policy" "tls" {
  bucket = aws_s3_bucket.input.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = [aws_s3_bucket.input.arn, "${aws_s3_bucket.input.arn}/*"]
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      },
      {
        Sid       = "DenyExplicitNonKMSAlgorithm"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:PutObject"
        Resource  = "${aws_s3_bucket.input.arn}/*"
        Condition = {
          Null            = { "s3:x-amz-server-side-encryption" = "false" }
          StringNotEquals = { "s3:x-amz-server-side-encryption" = "aws:kms" }
        }
      },
      {
        Sid       = "DenyExplicitWrongKey"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:PutObject"
        Resource  = "${aws_s3_bucket.input.arn}/*"
        Condition = {
          Null            = { "s3:x-amz-server-side-encryption-aws-kms-key-id" = "false" }
          StringNotEquals = { "s3:x-amz-server-side-encryption-aws-kms-key-id" = aws_kms_key.input.arn }
        }
      },
      {
        Sid       = "DenyExplicitKMSWithoutKey"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:PutObject"
        Resource  = "${aws_s3_bucket.input.arn}/*"
        Condition = {
          StringEquals = { "s3:x-amz-server-side-encryption" = "aws:kms" }
          Null         = { "s3:x-amz-server-side-encryption-aws-kms-key-id" = "true" }
        }
      }
    ]
  })
  depends_on = [aws_s3_bucket_public_access_block.input]
}

resource "aws_sqs_queue" "dead_letter" {
  name                      = "${local.prefix}-dlq"
  message_retention_seconds = 604800
  sqs_managed_sse_enabled   = true
}
resource "aws_sqs_queue" "input" {
  name                       = "${local.prefix}-input"
  visibility_timeout_seconds = 180
  message_retention_seconds  = 86400
  sqs_managed_sse_enabled    = true
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dead_letter.arn
    maxReceiveCount     = 5
  })
}
resource "aws_sqs_queue_redrive_allow_policy" "dead_letter" {
  queue_url = aws_sqs_queue.dead_letter.id
  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns   = [aws_sqs_queue.input.arn]
  })
}
resource "aws_sqs_queue_policy" "s3_publish" {
  queue_url = aws_sqs_queue.input.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AllowInputBucketNotifications"
      Effect    = "Allow"
      Principal = { Service = "s3.amazonaws.com" }
      Action    = "sqs:SendMessage"
      Resource  = aws_sqs_queue.input.arn
      Condition = {
        ArnEquals    = { "aws:SourceArn" = aws_s3_bucket.input.arn }
        StringEquals = { "aws:SourceAccount" = var.aws_account_id }
      }
    }]
  })
}
resource "aws_s3_bucket_notification" "input" {
  bucket = aws_s3_bucket.input.id
  queue {
    queue_arn     = aws_sqs_queue.input.arn
    events        = ["s3:ObjectCreated:*"]
    filter_prefix = "incoming/"
    filter_suffix = ".csv"
  }
  depends_on = [aws_sqs_queue_policy.s3_publish, aws_s3_bucket_versioning.input]
}
resource "aws_dynamodb_table" "results" {
  name         = "${local.prefix}-results"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "object_version_id"
  attribute {
    name = "object_version_id"
    type = "S"
  }
  point_in_time_recovery {
    enabled = true
  }
  server_side_encryption {
    enabled     = true
    kms_key_arn = aws_kms_key.workload.arn
  }
}
resource "aws_cloudwatch_log_group" "worker" {
  name              = "/aws/lambda/${local.worker_name}"
  retention_in_days = 365
  kms_key_id        = aws_kms_key.logs.arn
}
resource "aws_iam_role" "worker" {
  name                 = local.worker_name
  path                 = "/lab/"
  permissions_boundary = "arn:aws:iam::${var.aws_account_id}:policy/lab-bootstrap/lab-boundary"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "lambda.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
}
resource "aws_iam_role_policy" "worker" {
  name = "${local.worker_name}-policy"
  role = aws_iam_role.worker.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["s3:GetObjectVersion"], Resource = "${aws_s3_bucket.input.arn}/incoming/*" },
      {
        Sid      = "DecryptInputThroughS3Only"
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = aws_kms_key.input.arn
        Condition = {
          StringEquals = {
            "kms:ViaService"                   = "s3.${var.aws_region}.amazonaws.com"
            "kms:EncryptionContext:aws:s3:arn" = aws_s3_bucket.input.arn
          }
        }
      },
      { Effect = "Allow", Action = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"], Resource = aws_sqs_queue.input.arn },
      { Effect = "Allow", Action = ["dynamodb:PutItem"], Resource = aws_dynamodb_table.results.arn },
      {
        Sid      = "DecryptResultTableThroughDynamoDBOnly"
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = aws_kms_key.workload.arn
        Condition = {
          StringEquals = {
            "kms:ViaService"                                  = "dynamodb.${var.aws_region}.amazonaws.com"
            "kms:EncryptionContext:aws:dynamodb:tableName"    = aws_dynamodb_table.results.name
            "kms:EncryptionContext:aws:dynamodb:subscriberId" = var.aws_account_id
          }
        }
      },
      { Effect = "Allow", Action = ["logs:CreateLogStream", "logs:PutLogEvents"], Resource = "${aws_cloudwatch_log_group.worker.arn}:*" },
      { Effect = "Allow", Action = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncrypt*", "kms:GenerateDataKey*", "kms:DescribeKey"], Resource = aws_kms_key.logs.arn, Condition = { StringEquals = { "kms:ViaService" = "logs.${var.aws_region}.amazonaws.com" } } },
      { Effect = "Allow", Action = ["xray:PutTraceSegments", "xray:PutTelemetryRecords"], Resource = "*" },
      { Effect = "Allow", Action = ["ec2:CreateNetworkInterface", "ec2:DescribeNetworkInterfaces", "ec2:DescribeSubnets", "ec2:DeleteNetworkInterface", "ec2:AssignPrivateIpAddresses", "ec2:UnassignPrivateIpAddresses"], Resource = "*" },
      {
        Sid       = "DenyWorkerCodeENIManagement"
        Effect    = "Deny"
        Action    = ["ec2:CreateNetworkInterface", "ec2:DescribeNetworkInterfaces", "ec2:DescribeSubnets", "ec2:DeleteNetworkInterface", "ec2:AssignPrivateIpAddresses", "ec2:UnassignPrivateIpAddresses"]
        Resource  = "*"
        Condition = { ArnEquals = { "lambda:SourceFunctionArn" = local.worker_arn } }
      }
    ]
  })
}
resource "aws_lambda_function" "worker" {
  function_name           = local.worker_name
  role                    = aws_iam_role.worker.arn
  handler                 = "handler.lambda_handler"
  runtime                 = "python3.13"
  s3_bucket               = var.signed_release.bucket
  s3_key                  = var.signed_release.key
  s3_object_version       = var.signed_release.version
  code_signing_config_arn = aws_lambda_code_signing_config.worker.arn
  kms_key_arn             = aws_kms_key.workload.arn
  tracing_config {
    mode = "Active"
  }
  vpc_config {
    subnet_ids         = aws_subnet.private[*].id
    security_group_ids = [aws_security_group.worker.id]
  }
  timeout     = 25
  memory_size = 128
  # New sandbox accounts may have only 10 regional unreserved concurrency units.
  # Let the SQS event source mapping enforce its existing maximum concurrency of 5.
  reserved_concurrent_executions = -1
  environment {
    variables = {
      INPUT_BUCKET  = aws_s3_bucket.input.id
      RESULTS_TABLE = aws_dynamodb_table.results.name
    }
  }
  depends_on = [aws_iam_role_policy.worker]
}
resource "aws_lambda_event_source_mapping" "input" {
  event_source_arn        = aws_sqs_queue.input.arn
  function_name           = aws_lambda_function.worker.arn
  batch_size              = 5
  function_response_types = ["ReportBatchItemFailures"]
  scaling_config {
    maximum_concurrency = 5
  }
  depends_on = [aws_iam_role_policy.worker, aws_sqs_queue_redrive_allow_policy.dead_letter]
}
resource "aws_cloudwatch_metric_alarm" "dead_letter" {
  alarm_name          = "${local.prefix}-dead-letter"
  alarm_description   = "At least one message needs investigation; inspect the DLQ."
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateNumberOfMessagesVisible"
  dimensions          = { QueueName = aws_sqs_queue.dead_letter.name }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
}
resource "aws_cloudwatch_metric_alarm" "age" {
  alarm_name          = "${local.prefix}-queue-age"
  alarm_description   = "Oldest message exceeds 5 minutes; inspect throttling and failures."
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateAgeOfOldestMessage"
  dimensions          = { QueueName = aws_sqs_queue.input.name }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 300
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
}
output "input_bucket" { value = aws_s3_bucket.input.id }
output "results_table" { value = aws_dynamodb_table.results.name }
output "input_queue_url" { value = aws_sqs_queue.input.id }
output "dead_letter_queue_url" { value = aws_sqs_queue.dead_letter.id }
output "worker_name" { value = aws_lambda_function.worker.function_name }
