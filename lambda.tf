# ---------------------------------------------------------------------------
# LAMBDA FUNCTIONS - now using REAL source code, copied from the reference
# repo (darshilparmar/youtube-data-piepline-...) into lambda_src/. Since your
# project follows that repo's architecture, this is very likely close to (or
# exactly) your actual deployed code. Diff it against what's really in your
# Lambda console (Code tab -> compare) before trusting this to redeploy.
#
# Entry point is `lambda_function.lambda_handler` in all three, matching the
# repo's actual function names (not the `handler.handler` guess from before).
#
# NOTE: your json_to_parquet function shows "Layers (1)" in the console -
# this code uses pandas, which needs a Lambda layer (AWS's own pandas
# layer, or a custom one). `layers` is left as a variable below - fill in
# the real layer ARN with:
#   aws lambda get-function --function-name lambda-json-to-parquet-yt-pipeline --query "Configuration.Layers"
# ---------------------------------------------------------------------------

variable "pandas_layer_arn" {
  description = "ARN of the Lambda layer providing pandas (used by json_to_parquet and data_quality functions)"
  type        = string
  # Confirmed for json_to_parquet via `aws lambda get-function`. data_quality
  # wasn't checked separately - if its console shows a different layer ARN,
  # split this into two variables instead of sharing one.
  default = "arn:aws:lambda:ap-south-1:336392948345:layer:AWSSDKPandas-Python311:31"
}

data "archive_file" "ingest_zip" {
  type        = "zip"
  source_dir  = "${path.module}/lambda_src/ingest"
  output_path = "${path.module}/build/ingest.zip"
}

variable "youtube_api_key_secret_name" {
  description = "Name of the Secrets Manager secret holding the YouTube API key. Rotate the key in Google Cloud Console first (it was pasted in plaintext during setup and should be treated as compromised), then store the NEW key with: aws secretsmanager create-secret --name yt-pipeline/youtube-api-key --secret-string '<new-key>'"
  type        = string
  default     = "yt-pipeline/youtube-api-key"
}

data "aws_secretsmanager_secret_version" "youtube_api_key" {
  secret_id = var.youtube_api_key_secret_name
}

resource "aws_lambda_function" "ingest" {
  function_name    = "yt-pipeline-project-youtube-ingestion"
  role             = aws_iam_role.lambda_role.arn
  handler          = "lambda_function.lambda_handler"
  runtime          = "python3.11"
  timeout          = 300 # confirmed via terraform plan diff (was wrongly assumed 60)
  memory_size      = 512 # confirmed via terraform plan diff (default 128 was being force-applied)
  filename         = data.archive_file.ingest_zip.output_path
  source_code_hash = data.archive_file.ingest_zip.output_base64sha256

  # Real code reads os.environ["S3_BUCKET_BRONZE"] and os.environ["YOUTUBE_API_KEY"]
  # (both required, no defaults - KeyError/crash without them). API key comes
  # from Secrets Manager (see variable above) rather than being hardcoded here.
  # YOUTUBE_REGIONS confirmed as only 4 regions - matches the bronze_to_silver
  # job's push_down_predicate filter (ca,gb,us,in), so this is intentional,
  # not a bug: the pipeline is scoped to these 4 regions end-to-end.
  environment {
    variables = {
      S3_BUCKET_BRONZE    = aws_s3_bucket.bronze.bucket
      YOUTUBE_API_KEY     = data.aws_secretsmanager_secret_version.youtube_api_key.secret_string
      SNS_ALERT_TOPIC_ARN = aws_sns_topic.pipeline_alerts.arn
      YOUTUBE_REGIONS     = "US,GB,CA,IN"
    }
  }
}

data "archive_file" "data_quality_zip" {
  type        = "zip"
  source_dir  = "${path.module}/lambda_src/data_quality"
  output_path = "${path.module}/build/data_quality.zip"
}

resource "aws_lambda_function" "data_quality" {
  function_name = "yt-pipeline-project-data-quality"
  # IMPORTANT - the terraform plan diff showed the REAL currently-attached
  # role is yt-pipeline-lambda-role, NOT the dedicated
  # data-quality-role-hese2q7w we assumed from the earlier screenshot.
  # Using lambda_role here to match what's actually live and avoid an
  # unplanned role swap. If you'd rather this function use its own
  # dedicated role going forward, that's a deliberate change to make on
  # purpose (and separately) - not something to let terraform silently
  # "fix" via import reconciliation. Confirm anytime with:
  #   aws lambda get-function --function-name yt-pipeline-project-data-quality --query "Configuration.Role"
  role             = aws_iam_role.lambda_role.arn
  handler          = "lambda_function.lambda_handler"
  runtime          = "python3.11"
  timeout          = 303 # confirmed via aws lambda get-function (was wrongly assumed 60)
  memory_size      = 512 # confirmed via aws lambda get-function
  filename         = data.archive_file.data_quality_zip.output_path
  source_code_hash = data.archive_file.data_quality_zip.output_base64sha256
  layers           = var.pandas_layer_arn != "" ? [var.pandas_layer_arn] : null

  # Real env vars per terraform plan: SNS_ALERT_TOPIC_ARN (matches code) and
  # S3_ATHENA_OUTPUT (not seen in the dq_lambda.py snippet we have - the
  # live code may differ slightly, e.g. use ctas_approach=True somewhere,
  # which needs an Athena results location). S3_BUCKET_SILVER is NOT
  # actually set in the real function (even though the code imports it),
  # so it's dropped here to match reality.
  environment {
    variables = {
      SNS_ALERT_TOPIC_ARN = aws_sns_topic.pipeline_alerts.arn
      S3_ATHENA_OUTPUT    = "s3://${aws_s3_bucket.athena_results.bucket}/query-results/"
    }
  }
}

data "archive_file" "json_to_parquet_zip" {
  type        = "zip"
  source_dir  = "${path.module}/lambda_src/json_to_parquet"
  output_path = "${path.module}/build/json_to_parquet.zip"
}

resource "aws_lambda_function" "json_to_parquet" {
  function_name    = "lambda-json-to-parquet-yt-pipeline"
  role             = aws_iam_role.lambda_role.arn
  handler          = "lambda_function.lambda_handler"
  runtime          = "python3.11"
  timeout          = 300 # confirmed via aws lambda get-function (was wrongly assumed 60)
  memory_size      = 512 # confirmed via aws lambda get-function
  filename         = data.archive_file.json_to_parquet_zip.output_path
  source_code_hash = data.archive_file.json_to_parquet_zip.output_base64sha256
  layers           = var.pandas_layer_arn != "" ? [var.pandas_layer_arn] : null

  # Real env vars confirmed via aws lambda get-function, EXCEPT
  # SNS_TOPIC_ALERT_ARN - the actual deployed Lambda code reads
  # os.environ.get("SNS_ALERT_TOPIC_ARN", ...) (note the word order), which
  # doesn't match the currently-deployed env var name. That means alerts on
  # failure have been silently never firing (send_alert() just no-ops on
  # empty string, no error is raised). Fixing the env var NAME here to match
  # what the code actually reads - this is the actual bug fix. On next
  # apply this will change the env var key in AWS, which resolves it.
  environment {
    variables = {
      S3_BUCKET_SILVER    = aws_s3_bucket.silver.bucket
      GLUE_DB_SILVER      = aws_glue_catalog_database.silver_db.name
      SNS_ALERT_TOPIC_ARN = aws_sns_topic.pipeline_alerts.arn
    }
  }
}

# ---------------------------------------------------------------------------
# S3 -> Lambda trigger: bronze bucket invokes json_to_parquet directly on
# new objects. This is what you actually configured (not EventBridge, not a
# Glue Trigger - a native S3 event notification).
#
# TODO: confirm the exact event type and any prefix/suffix filter with:
#   aws s3api get-bucket-notification-configuration --bucket yt-pipeline-project-bronze-bucket
# and adjust `events` / add `filter_prefix` / `filter_suffix` below to match.
# ---------------------------------------------------------------------------

resource "aws_lambda_permission" "allow_s3_invoke_json_to_parquet" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.json_to_parquet.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = aws_s3_bucket.bronze.arn
}

resource "aws_s3_bucket_notification" "bronze_trigger" {
  bucket = aws_s3_bucket.bronze.id

  lambda_function {
    lambda_function_arn = aws_lambda_function.json_to_parquet.arn
    events              = ["s3:ObjectCreated:*"]
    # Only fire on the reference-data JSON files - the main statistics data
    # is handled separately by the Glue job, so triggering on the whole
    # bucket would fire json_to_parquet on files it shouldn't touch.
    filter_prefix = "youtube/raw_statistics_reference_data/"
    filter_suffix = ".json"
  }

  depends_on = [aws_lambda_permission.allow_s3_invoke_json_to_parquet]
}
