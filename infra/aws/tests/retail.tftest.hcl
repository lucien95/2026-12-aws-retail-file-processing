mock_provider "aws" {}

override_resource {
  target = aws_kms_key.input
  values = { arn = "arn:aws:kms:us-east-1:111111111111:key/11111111-1111-4111-8111-111111111111" }
}
override_resource {
  target = aws_iam_role.worker
  values = { arn = "arn:aws:iam::111111111111:role/lab/retail-worker" }
}
override_resource {
  target = aws_sqs_queue.input
  values = {
    arn = "arn:aws:sqs:us-east-1:111111111111:retail-input"
    id  = "https://sqs.us-east-1.amazonaws.com/111111111111/retail-input"
  }
}
override_resource {
  target = aws_sqs_queue.dead_letter
  values = {
    arn = "arn:aws:sqs:us-east-1:111111111111:retail-dlq"
    id  = "https://sqs.us-east-1.amazonaws.com/111111111111/retail-dlq"
  }
}
override_resource {
  target = aws_s3_bucket.input
  values = {
    arn = "arn:aws:s3:::retail-test-input"
    id  = "retail-test-input"
  }
}
override_resource {
  target = aws_dynamodb_table.results
  values = { arn = "arn:aws:dynamodb:us-east-1:111111111111:table/retail-results" }
}
override_resource {
  target = aws_cloudwatch_log_group.worker
  values = { arn = "arn:aws:logs:us-east-1:111111111111:log-group:/aws/lambda/retail-worker" }
}

variables {
  aws_account_id = "111111111111"
  aws_region     = "us-east-1"
}
run "retail_guardrails" {
  command = apply # mock provider only, never AWS
  assert {
    condition     = aws_s3_bucket_versioning.input.versioning_configuration[0].status == "Enabled"
    error_message = "Versioned input is required for replay-safe processing."
  }
  assert {
    condition     = aws_s3_bucket_public_access_block.input.block_public_acls && aws_s3_bucket_public_access_block.input.block_public_policy && aws_s3_bucket_public_access_block.input.ignore_public_acls && aws_s3_bucket_public_access_block.input.restrict_public_buckets
    error_message = "Input must be private."
  }
  assert {
    condition     = aws_sqs_queue.input.visibility_timeout_seconds >= 6 * aws_lambda_function.worker.timeout
    error_message = "Visibility timeout should cover Lambda retries."
  }
  assert {
    condition     = jsondecode(aws_sqs_queue.input.redrive_policy).maxReceiveCount == 5
    error_message = "Failures must reach the DLQ after retries."
  }
  assert {
    condition     = contains(aws_lambda_event_source_mapping.input.function_response_types, "ReportBatchItemFailures")
    error_message = "Partial batch failures must be enabled."
  }
  assert {
    condition     = aws_iam_role.worker.path == "/lab/" && endswith(aws_iam_role.worker.permissions_boundary, ":policy/lab-bootstrap/lab-boundary")
    error_message = "Use the existing sandbox role boundary."
  }
  assert {
    condition     = aws_kms_key.input.enable_key_rotation && aws_kms_key.input.deletion_window_in_days == 7
    error_message = "The dedicated customer key must rotate and have a documented deletion window."
  }
  assert {
    condition = (
      one(aws_s3_bucket_server_side_encryption_configuration.input.rule).bucket_key_enabled &&
      one(one(aws_s3_bucket_server_side_encryption_configuration.input.rule).apply_server_side_encryption_by_default).sse_algorithm == "aws:kms" &&
      one(one(aws_s3_bucket_server_side_encryption_configuration.input.rule).apply_server_side_encryption_by_default).kms_master_key_id == aws_kms_key.input.arn
    )
    error_message = "Use the dedicated customer-managed key and an S3 Bucket Key."
  }
  assert {
    condition = length([for s in jsondecode(aws_iam_role_policy.worker.policy).Statement : s if try(s.Sid, "") == "DecryptInputThroughS3Only" &&
      tostring(s.Resource) == aws_kms_key.input.arn &&
      try(s.Condition.StringEquals["kms:ViaService"], "") == "s3.us-east-1.amazonaws.com" &&
      try(s.Condition.StringEquals["kms:EncryptionContext:aws:s3:arn"], "") == aws_s3_bucket.input.arn
    ]) == 1
    error_message = "Only decrypt via S3 for this bucket with the dedicated key."
  }
  assert {
    condition     = aws_dynamodb_table.results.hash_key == "object_version_id"
    error_message = "Results must be keyed by immutable object version."
  }
}
