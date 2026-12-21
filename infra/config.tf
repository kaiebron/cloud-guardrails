# Bucket where AWS Config saves its history.
resource "aws_s3_bucket" "config" {
  #checkov:skip=CKV_AWS_18:Access logging needs a second bucket; skipped to keep a student account near $0.
  #checkov:skip=CKV_AWS_144:Cross-region replication doubles storage cost for a single-person demo.
  #checkov:skip=CKV_AWS_145:SSE-S3 instead of a KMS key, which costs $1 a month.
  #checkov:skip=CKV2_AWS_62:No consumer for event notifications on the Config history bucket.
  bucket        = "cloud-guardrails-config-${data.aws_caller_identity.current.account_id}" # CHANGED: name set directly
  force_destroy = true                                                                     # CHANGED: lets a destroy empty it first
}

resource "aws_s3_bucket_versioning" "config" {
  bucket = aws_s3_bucket.config.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "config" {
  bucket = aws_s3_bucket.config.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "config" {
  bucket                  = aws_s3_bucket.config.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "config" {
  bucket = aws_s3_bucket.config.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# Delete Config history after 90 days so storage stays at cents.
resource "aws_s3_bucket_lifecycle_configuration" "config" {
  bucket = aws_s3_bucket.config.id

  rule {
    id     = "expire-old-config-history"
    status = "Enabled"
    filter {}

    expiration { # CHANGED: new, deletes current files too
      days = 90
    }

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.config]
}