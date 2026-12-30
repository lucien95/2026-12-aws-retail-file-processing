# Artifact stage, separate state. Plan only until owner approves. Must precede workload plan.
terraform {
  required_version = ">= 1.17.0, < 2.0.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }
  # Use the approved bootstrap state bucket with a separate state key supplied at init.
  backend "s3" {}
}
variable "aws_account_id" {
  type = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "Use an explicitly approved sandbox ID."
  }
}
variable "aws_region" {
  type = string
}
locals {
  lab  = jsondecode(file("${path.module}/../lab.json"))
  name = "lab-retail-artifact-${var.aws_account_id}-${var.aws_region}"
  tags = { lab = local.lab.slug, owner = local.lab.owner, ttl = local.lab.ttl }
}
provider "aws" {
  region              = var.aws_region
  allowed_account_ids = [var.aws_account_id]
  default_tags {
    tags = local.tags
  }
}
resource "aws_kms_key" "artifact" {
  description             = "Signing-stage artifact encryption"
  enable_key_rotation     = true
  deletion_window_in_days = 7
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Sid = "EnableAccountIAMDelegation", Effect = "Allow", Principal = { AWS = "arn:aws:iam::${var.aws_account_id}:root" }, Action = "kms:*", Resource = "*" }]
  })
}
resource "aws_s3_bucket" "artifact" {
  bucket        = local.name
  force_destroy = true
}
resource "aws_s3_bucket_public_access_block" "artifact" {
  bucket                  = aws_s3_bucket.artifact.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
resource "aws_s3_bucket_ownership_controls" "artifact" {
  bucket = aws_s3_bucket.artifact.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}
resource "aws_s3_bucket_versioning" "artifact" {
  bucket = aws_s3_bucket.artifact.id
  versioning_configuration {
    status = "Enabled"
  }
}
resource "aws_s3_bucket_server_side_encryption_configuration" "artifact" {
  bucket = aws_s3_bucket.artifact.id
  rule {
    bucket_key_enabled = true
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.artifact.arn
    }
  }
}
resource "aws_s3_bucket_policy" "tls" {
  bucket = aws_s3_bucket.artifact.id
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Sid = "DenyInsecureTransport", Effect = "Deny", Principal = "*", Action = "s3:*", Resource = [aws_s3_bucket.artifact.arn, "${aws_s3_bucket.artifact.arn}/*"], Condition = { Bool = { "aws:SecureTransport" = "false" } } }]
  })
}
resource "aws_s3_bucket_lifecycle_configuration" "artifact" {
  bucket = aws_s3_bucket.artifact.id
  rule {
    id     = "abort-incomplete"
    status = "Enabled"
    filter {}
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
  depends_on = [aws_s3_bucket_versioning.artifact]
}
resource "aws_signer_signing_profile" "worker" {
  name_prefix = "retail_worker_"
  platform_id = "AWSLambda-SHA384-ECDSA"
  signature_validity_period {
    value = 14
    type  = "DAYS"
  }
}
output "artifact_bucket" { value = aws_s3_bucket.artifact.id }
output "signing_profile_name" { value = aws_signer_signing_profile.worker.name }
output "signing_profile_version_arn" { value = aws_signer_signing_profile.worker.version_arn }


# Terminal access logging destination for the signing stage, in the same region.
resource "aws_s3_bucket" "audit" {
  bucket        = "${local.name}-audit"
  force_destroy = true
}
resource "aws_s3_bucket_public_access_block" "audit" {
  bucket                  = aws_s3_bucket.audit.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
resource "aws_s3_bucket_ownership_controls" "audit" {
  bucket = aws_s3_bucket.audit.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}
resource "aws_s3_bucket_versioning" "audit" {
  bucket = aws_s3_bucket.audit.id
  versioning_configuration {
    status = "Enabled"
  }
}
resource "aws_s3_bucket_server_side_encryption_configuration" "audit" {
  bucket = aws_s3_bucket.audit.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}
resource "aws_s3_bucket_lifecycle_configuration" "audit" {
  bucket = aws_s3_bucket.audit.id
  rule {
    id     = "audit-retention"
    status = "Enabled"
    filter {}
    expiration {
      days = 365
    }
    noncurrent_version_expiration {
      noncurrent_days = 365
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
  depends_on = [aws_s3_bucket_versioning.audit]
}
resource "aws_s3_bucket_policy" "audit" {
  bucket = aws_s3_bucket.audit.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "DenyInsecureTransport", Effect = "Deny", Principal = "*", Action = "s3:*", Resource = [aws_s3_bucket.audit.arn, "${aws_s3_bucket.audit.arn}/*"], Condition = { Bool = { "aws:SecureTransport" = "false" } } },
      { Sid = "ArtifactLogDelivery", Effect = "Allow", Principal = { Service = "logging.s3.amazonaws.com" }, Action = "s3:PutObject", Resource = "${aws_s3_bucket.audit.arn}/access/*", Condition = { ArnLike = { "aws:SourceArn" = aws_s3_bucket.artifact.arn }, StringEquals = { "aws:SourceAccount" = var.aws_account_id } } }
    ]
  })
  depends_on = [aws_s3_bucket_public_access_block.audit]
}
resource "aws_s3_bucket_logging" "artifact" {
  bucket        = aws_s3_bucket.artifact.id
  target_bucket = aws_s3_bucket.audit.id
  target_prefix = "access/"
  depends_on    = [aws_s3_bucket_policy.audit, aws_s3_bucket_ownership_controls.audit]
}
