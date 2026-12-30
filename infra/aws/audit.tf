# Terminal server-access log destination: S3 requires regional SSE-S3, not KMS.
resource "aws_s3_bucket" "audit_primary" {
  bucket        = "lab-retail-${var.aws_account_id}-${var.aws_region}-audit"
  force_destroy = true
}
resource "aws_s3_bucket_public_access_block" "audit_primary" {
  bucket                  = aws_s3_bucket.audit_primary.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
resource "aws_s3_bucket_ownership_controls" "audit_primary" {
  bucket = aws_s3_bucket.audit_primary.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}
resource "aws_s3_bucket_versioning" "audit_primary" {
  bucket = aws_s3_bucket.audit_primary.id
  versioning_configuration {
    status = "Enabled"
  }
}
resource "aws_s3_bucket_server_side_encryption_configuration" "audit_primary" {
  bucket = aws_s3_bucket.audit_primary.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}
resource "aws_s3_bucket_lifecycle_configuration" "audit_primary" {
  bucket = aws_s3_bucket.audit_primary.id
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
  depends_on = [aws_s3_bucket_versioning.audit_primary]
}
resource "aws_s3_bucket_policy" "audit_primary" {
  bucket = aws_s3_bucket.audit_primary.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "DenyInsecureTransport", Effect = "Deny", Principal = "*", Action = "s3:*", Resource = [aws_s3_bucket.audit_primary.arn, "${aws_s3_bucket.audit_primary.arn}/*"], Condition = { Bool = { "aws:SecureTransport" = "false" } } },
      { Sid = "SourceBucketLogDelivery", Effect = "Allow", Principal = { Service = "logging.s3.amazonaws.com" }, Action = "s3:PutObject", Resource = "${aws_s3_bucket.audit_primary.arn}/access/*", Condition = { ArnLike = { "aws:SourceArn" = aws_s3_bucket.input.arn }, StringEquals = { "aws:SourceAccount" = var.aws_account_id } } }
    ]
  })
  depends_on = [aws_s3_bucket_public_access_block.audit_primary]
}
resource "aws_s3_bucket_logging" "input" {
  bucket        = aws_s3_bucket.input.id
  target_bucket = aws_s3_bucket.audit_primary.id
  target_prefix = "access/"
  depends_on    = [aws_s3_bucket_policy.audit_primary, aws_s3_bucket_ownership_controls.audit_primary]
}

# Terminal server-access log destination: S3 requires regional SSE-S3, not KMS.
resource "aws_s3_bucket" "audit_replica" {
  provider      = aws.replica
  bucket        = "lab-retail-${var.aws_account_id}-${local.replica_region}-audit"
  force_destroy = true
}
resource "aws_s3_bucket_public_access_block" "audit_replica" {
  provider                = aws.replica
  bucket                  = aws_s3_bucket.audit_replica.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
resource "aws_s3_bucket_ownership_controls" "audit_replica" {
  provider = aws.replica
  bucket   = aws_s3_bucket.audit_replica.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}
resource "aws_s3_bucket_versioning" "audit_replica" {
  provider = aws.replica
  bucket   = aws_s3_bucket.audit_replica.id
  versioning_configuration {
    status = "Enabled"
  }
}
resource "aws_s3_bucket_server_side_encryption_configuration" "audit_replica" {
  provider = aws.replica
  bucket   = aws_s3_bucket.audit_replica.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}
resource "aws_s3_bucket_lifecycle_configuration" "audit_replica" {
  provider = aws.replica
  bucket   = aws_s3_bucket.audit_replica.id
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
  depends_on = [aws_s3_bucket_versioning.audit_replica]
}
resource "aws_s3_bucket_policy" "audit_replica" {
  provider = aws.replica
  bucket   = aws_s3_bucket.audit_replica.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "DenyInsecureTransport", Effect = "Deny", Principal = "*", Action = "s3:*", Resource = [aws_s3_bucket.audit_replica.arn, "${aws_s3_bucket.audit_replica.arn}/*"], Condition = { Bool = { "aws:SecureTransport" = "false" } } },
      { Sid = "SourceBucketLogDelivery", Effect = "Allow", Principal = { Service = "logging.s3.amazonaws.com" }, Action = "s3:PutObject", Resource = "${aws_s3_bucket.audit_replica.arn}/access/*", Condition = { ArnLike = { "aws:SourceArn" = aws_s3_bucket.replica.arn }, StringEquals = { "aws:SourceAccount" = var.aws_account_id } } }
    ]
  })
  depends_on = [aws_s3_bucket_public_access_block.audit_replica]
}
resource "aws_s3_bucket_logging" "replica" {
  provider      = aws.replica
  bucket        = aws_s3_bucket.replica.id
  target_bucket = aws_s3_bucket.audit_replica.id
  target_prefix = "access/"
  depends_on    = [aws_s3_bucket_policy.audit_replica, aws_s3_bucket_ownership_controls.audit_replica]
}
