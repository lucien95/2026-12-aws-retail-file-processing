# Primary-region controls. No public subnets, IGW, NAT or unrestricted Internet route.
locals {
  worker_arn     = "arn:aws:lambda:${var.aws_region}:${var.aws_account_id}:function:${local.worker_name}"
  worker_log_arn = "arn:aws:logs:${var.aws_region}:${var.aws_account_id}:log-group:/aws/lambda/${local.worker_name}"
  flow_log_arn   = "arn:aws:logs:${var.aws_region}:${var.aws_account_id}:log-group:/aws/vpc/${local.prefix}"
}

resource "aws_kms_key" "workload" {
  description             = "Dedicated key for DynamoDB and Lambda environment encryption"
  enable_key_rotation     = true
  deletion_window_in_days = 7
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Sid = "EnableAccountIAMDelegation", Effect = "Allow", Principal = { AWS = "arn:aws:iam::${var.aws_account_id}:root" }, Action = "kms:*", Resource = "*" }]
  })
}
resource "aws_kms_key" "logs" {
  description             = "Key for the exact worker and flow log groups"
  enable_key_rotation     = true
  deletion_window_in_days = 7
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "EnableAccountIAMDelegation", Effect = "Allow", Principal = { AWS = "arn:aws:iam::${var.aws_account_id}:root" }, Action = "kms:*", Resource = "*" },
      {
        Sid       = "RegionalCloudWatchLogs"
        Effect    = "Allow"
        Principal = { Service = "logs.${var.aws_region}.amazonaws.com" }
        Action    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncrypt*", "kms:GenerateDataKey*", "kms:DescribeKey"]
        Resource  = "*"
        Condition = { ArnEquals = { "kms:EncryptionContext:aws:logs:arn" = [local.worker_log_arn, local.flow_log_arn] } }
      }
    ]
  })
}

variable "private_az_ids" {
  description = "Stable zone IDs for either approved region; independent of AZ name mapping."
  type        = list(string)
  default     = null
  validation {
    condition     = var.private_az_ids == null ? true : length(var.private_az_ids) == 2 && length(toset(var.private_az_ids)) == 2
    error_message = "Pin two distinct AZ IDs appropriate to the approved region."
  }
}
locals {
  selected_az_ids = var.private_az_ids != null ? var.private_az_ids : (var.aws_region == "us-east-1" ? ["use1-az1", "use1-az2"] : ["use2-az1", "use2-az2"])
}
resource "aws_vpc" "worker" {
  cidr_block           = "10.42.0.0/24"
  enable_dns_support   = true
  enable_dns_hostnames = true
}
resource "aws_default_security_group" "restrict" {
  vpc_id = aws_vpc.worker.id
}
resource "aws_subnet" "private" {
  count                   = 2
  vpc_id                  = aws_vpc.worker.id
  cidr_block              = cidrsubnet(aws_vpc.worker.cidr_block, 2, count.index)
  availability_zone_id    = local.selected_az_ids[count.index]
  map_public_ip_on_launch = false
}
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.worker.id
}
resource "aws_route_table_association" "private" {
  count          = 2
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.worker.id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = "*", Action = "s3:GetObjectVersion", Resource = "${aws_s3_bucket.input.arn}/incoming/*" }]
  })
}
resource "aws_vpc_endpoint" "dynamodb" {
  vpc_id            = aws_vpc.worker.id
  service_name      = "com.amazonaws.${var.aws_region}.dynamodb"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = "*", Action = "dynamodb:PutItem", Resource = aws_dynamodb_table.results.arn }]
  })
}
resource "aws_security_group" "worker" {
  name        = "${local.prefix}-worker"
  description = "Egress only through S3 and DynamoDB gateway endpoint prefix lists"
  vpc_id      = aws_vpc.worker.id
}
resource "aws_vpc_security_group_egress_rule" "s3" {
  security_group_id = aws_security_group.worker.id
  prefix_list_id    = aws_vpc_endpoint.s3.prefix_list_id
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  description       = "HTTPS to S3 managed prefix list"
}
resource "aws_vpc_security_group_egress_rule" "dynamodb" {
  security_group_id = aws_security_group.worker.id
  prefix_list_id    = aws_vpc_endpoint.dynamodb.prefix_list_id
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  description       = "HTTPS to DynamoDB managed prefix list"
}
resource "aws_cloudwatch_log_group" "flow" {
  name              = "/aws/vpc/${local.prefix}"
  retention_in_days = 365
  kms_key_id        = aws_kms_key.logs.arn
}
resource "aws_iam_role" "flow" {
  name                 = "${local.prefix}-flow"
  path                 = "/lab/"
  permissions_boundary = "arn:aws:iam::${var.aws_account_id}:policy/lab-bootstrap/lab-boundary"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "vpc-flow-logs.amazonaws.com" }, Action = "sts:AssumeRole", Condition = { StringEquals = { "aws:SourceAccount" = var.aws_account_id }, ArnLike = { "aws:SourceArn" = "arn:aws:ec2:${var.aws_region}:${var.aws_account_id}:vpc-flow-log/*" } } }]
  })
}
resource "aws_iam_role_policy" "flow" {
  name = "${local.prefix}-flow"
  role = aws_iam_role.flow.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams"], Resource = "${local.flow_log_arn}:*" },
      { Effect = "Allow", Action = ["logs:DescribeLogGroups"], Resource = "*" },
      { Effect = "Allow", Action = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncrypt*", "kms:GenerateDataKey*", "kms:DescribeKey"], Resource = aws_kms_key.logs.arn, Condition = { StringEquals = { "kms:ViaService" = "logs.${var.aws_region}.amazonaws.com" } } }
    ]
  })
}
resource "aws_flow_log" "worker" {
  vpc_id                   = aws_vpc.worker.id
  traffic_type             = "ALL"
  log_destination_type     = "cloud-watch-logs"
  log_destination          = aws_cloudwatch_log_group.flow.arn
  iam_role_arn             = aws_iam_role.flow.arn
  max_aggregation_interval = 60
  depends_on               = [aws_iam_role_policy.flow]
}

# Signing config enforces signatures. A separate, approved artifact-stage signing job
# provides the immutable S3 version and profile. There is intentionally no unsigned fallback.
variable "signed_release" {
  description = "Manifest of the already signed Lambda ZIP and its trusted profile version."
  sensitive   = true
  type = object({
    bucket              = string
    key                 = string
    version             = string
    signing_profile_arn = string
  })
  validation {
    condition     = alltrue([for v in values(var.signed_release) : length(trimspace(v)) > 0]) && can(regex("^arn:aws:signer:", var.signed_release.signing_profile_arn))
    error_message = "Provide a signed artifact S3 version and trusted AWS Signer profile version ARN."
  }
}
resource "terraform_data" "signed_release_guard" {
  lifecycle {
    precondition {
      condition = (
        var.signed_release.bucket == "lab-retail-artifact-${var.aws_account_id}-${var.aws_region}" &&
        startswith(var.signed_release.key, "signed/") &&
        var.signed_release.version != "null" &&
        startswith(var.signed_release.signing_profile_arn, "arn:aws:signer:${var.aws_region}:${var.aws_account_id}:/signing-profiles/")
      )
      error_message = "Signed manifest must reference the sandbox's own versioned artifact bucket and regional trusted profile."
    }
  }
}
resource "aws_lambda_code_signing_config" "worker" {
  depends_on = [terraform_data.signed_release_guard]
  allowed_publishers {
    signing_profile_version_arns = [var.signed_release.signing_profile_arn]
  }
  policies {
    untrusted_artifact_on_deployment = "Enforce"
  }
  description = "Require the explicitly approved signing profile for retail worker releases"
}
