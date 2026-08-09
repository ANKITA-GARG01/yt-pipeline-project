# ---------------------------------------------------------------------------
# S3 BUCKETS - matches your real bronze/silver/gold + scripts + athena results
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "bronze" {
  bucket = "yt-pipeline-project-bronze-bucket"
}

resource "aws_s3_bucket" "silver" {
  bucket = "yt-pipeline-project-silver-bucket"
}

resource "aws_s3_bucket" "gold" {
  bucket = "yt-pipeline-project-gold-bucket"
}

resource "aws_s3_bucket" "scripts" {
  bucket = "yt-pipeline-project-scripts-bucket"
}

resource "aws_s3_bucket" "athena_results" {
  bucket = "yt-pipeline-project-glue-athena-query-results"
}

# TODO: confirm whether you already have a lifecycle rule set on bronze from
# earlier in this conversation. If so, add it here to match reality, e.g.:
#
# resource "aws_s3_bucket_lifecycle_configuration" "bronze_expiration" {
#   bucket = aws_s3_bucket.bronze.id
#   rule {
#     id     = "expire-old-raw-data"
#     status = "Enabled"
#     filter { prefix = "youtube/raw_statistics/" }
#     expiration { days = 14 }
#   }
# }
