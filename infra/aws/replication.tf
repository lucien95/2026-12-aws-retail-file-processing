# Same-account cross-region encrypted object protection, not a claim of full app failover.
locals {
  replica_region = var.aws_region == "us-east-1" ? "us-east-2" : "us-east-1"
}
resource "terraform_data" "region_guard" {
  lifecycle {
    precondition {
      condition     = contains(["us-east-1", "us-east-2"], var.aws_region) && var.aws_region != local.replica_region
      error_message = "Primary must be us-east-1 or us-east-2; bootstrap must allow the paired replica region."
    }
  }
}
resource "aws_kms_key" "replica" {
  provider                = aws.replica
  description             = "Replica input encryption key"
  enable_key_rotation     = true
  deletion_window_in_days = 7
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Sid = "EnableAccountIAMDelegation", Effect = "Allow", Principal = { AWS = "arn:aws:iam::${var.aws_account_id}:root" }, Action = "kms:*", Resource = "*" }]
  })
}
resource "aws_s3_bucket" "replica" {
  provider      = aws.replica
  bucket        = "lab-retail-${var.aws_account_id}-${local.replica_region}-replica"
  force_destroy = true
  depends_on    = [terraform_data.region_guard]
}
resource "aws_s3_bucket_public_access_block" "replica" {
  provider                = aws.replica
  bucket                  = aws_s3_bucket.replica.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
resource "aws_s3_bucket_ownership_controls" "replica" {
  provider = aws.replica
  bucket   = aws_s3_bucket.replica.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}
resource "aws_s3_bucket_versioning" "replica" {
  provider = aws.replica
  bucket   = aws_s3_bucket.replica.id
  versioning_configuration {
    status = "Enabled"
  }
}
resource "aws_s3_bucket_server_side_encryption_configuration" "replica" {
  provider = aws.replica
  bucket   = aws_s3_bucket.replica.id
  rule {
    bucket_key_enabled = true
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.replica.arn
    }
  }
}
resource "aws_s3_bucket_lifecycle_configuration" "replica" {
  provider = aws.replica
  bucket   = aws_s3_bucket.replica.id
  rule {
    id     = "abort-incomplete-uploads"
    status = "Enabled"
    filter {}
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
  depends_on = [aws_s3_bucket_versioning.replica]
}
resource "aws_s3_bucket_policy" "replica" {
  provider = aws.replica
  bucket   = aws_s3_bucket.replica.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid = "DenyInsecureTransport", Effect = "Deny", Principal = "*", Action = "s3:*", Resource = [aws_s3_bucket.replica.arn, "${aws_s3_bucket.replica.arn}/*"], Condition = { Bool = { "aws:SecureTransport" = "false" } }
    }]
  })
}
resource "aws_iam_role" "replication" {
  name                 = "${local.prefix}-replication"
  path                 = "/lab/"
  permissions_boundary = "arn:aws:iam::${var.aws_account_id}:policy/lab-bootstrap/lab-boundary"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "s3.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
}
resource "aws_iam_role_policy" "replication" {
  name = "${local.prefix}-replication"
  role = aws_iam_role.replication.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["s3:GetReplicationConfiguration", "s3:ListBucket"], Resource = aws_s3_bucket.input.arn },
      { Effect = "Allow", Action = ["s3:GetObjectVersionForReplication", "s3:GetObjectVersionAcl", "s3:GetObjectVersionTagging"], Resource = "${aws_s3_bucket.input.arn}/incoming/*" },
      { Effect = "Allow", Action = ["s3:ReplicateObject", "s3:ReplicateTags"], Resource = "${aws_s3_bucket.replica.arn}/incoming/*" },
      { Effect = "Allow", Action = ["kms:Decrypt"], Resource = aws_kms_key.input.arn, Condition = { StringEquals = { "kms:ViaService" = "s3.${var.aws_region}.amazonaws.com", "kms:EncryptionContext:aws:s3:arn" = aws_s3_bucket.input.arn } } },
      { Effect = "Allow", Action = ["kms:Encrypt", "kms:Decrypt", "kms:GenerateDataKey"], Resource = aws_kms_key.replica.arn, Condition = { StringEquals = { "kms:ViaService" = "s3.${local.replica_region}.amazonaws.com", "kms:EncryptionContext:aws:s3:arn" = aws_s3_bucket.replica.arn } } }
    ]
  })
}
resource "aws_s3_bucket_replication_configuration" "input" {
  bucket = aws_s3_bucket.input.id
  role   = aws_iam_role.replication.arn
  rule {
    id       = "incoming-cross-region"
    status   = "Enabled"
    priority = 1
    filter {
      prefix = "incoming/"
    }
    delete_marker_replication {
      status = "Disabled"
    }
    source_selection_criteria {
      sse_kms_encrypted_objects {
        status = "Enabled"
      }
    }
    destination {
      bucket = aws_s3_bucket.replica.arn
      encryption_configuration {
        replica_kms_key_id = aws_kms_key.replica.arn
      }
    }
  }
  depends_on = [aws_s3_bucket_versioning.input, aws_s3_bucket_versioning.replica, aws_iam_role_policy.replication, aws_s3_bucket_server_side_encryption_configuration.replica]
}
