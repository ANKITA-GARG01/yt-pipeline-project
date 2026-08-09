# ---------------------------------------------------------------------------
# ATHENA WORKGROUP - "primary" already exists (confirmed via
# `aws athena list-work-groups`) but has no default query result location
# configured. That's the root cause of the data_quality Lambda's error:
#   "Waiter BucketExists failed: Max attempts exceeded... 404"
# wr.athena.read_sql_query() with ctas_approach=False falls back to the
# workgroup's configured output location when none is passed explicitly -
# with nothing configured, it tries a bucket that doesn't exist. Pointing
# the workgroup at the existing athena_results bucket fixes this.
# ---------------------------------------------------------------------------

resource "aws_athena_workgroup" "primary" {
  name = "primary"

  configuration {
    enforce_workgroup_configuration    = false
    publish_cloudwatch_metrics_enabled = true

    result_configuration {
      output_location = "s3://${aws_s3_bucket.athena_results.bucket}/query-results/"
    }
  }
}
