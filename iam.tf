# ---------------------------------------------------------------------------
# IAM ROLES - matches your real role names.
#
# IMPORTANT: `terraform import` for an IAM role only imports the role itself
# (trust policy + name) - it does NOT automatically import inline policies or
# attached managed policy ARNs into this configuration. After importing,
# run:
#   aws iam list-role-policies --role-name yt-pipeline-glue-role
#   aws iam list-attached-role-policies --role-name yt-pipeline-glue-role
# for each role, then add matching aws_iam_role_policy /
# aws_iam_role_policy_attachment resources below so `terraform plan` doesn't
# show your existing permissions as "to be destroyed".
# ---------------------------------------------------------------------------

resource "aws_iam_role" "glue_role" {
  name        = "yt-pipeline-glue-role"
  description = "Allows Glue to call AWS services on your behalf. "

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "glue.amazonaws.com" }
    }]
  })
}

# Real policy adapted from the reference repo's yt-data-pipeline-glue-access.json,
# with your actual bucket names substituted in.
resource "aws_iam_role_policy" "glue_s3_access" {
  name = "yt-pipeline-glue-policy" # real name confirmed via aws iam list-role-policies
  role = aws_iam_role.glue_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "Statement1" # real deployed Sid (confirmed via terraform plan) - not a custom name
      Effect = "Allow"
      Action = ["s3:GetObject", "s3:PutObject", "s3:ListBucket", "s3:DeleteObject"]
      Resource = [
        "${aws_s3_bucket.bronze.arn}/*", "${aws_s3_bucket.bronze.arn}/",
        "${aws_s3_bucket.silver.arn}/*", "${aws_s3_bucket.silver.arn}/",
        "${aws_s3_bucket.gold.arn}/*", "${aws_s3_bucket.gold.arn}/",
        "${aws_s3_bucket.scripts.arn}/*", "${aws_s3_bucket.scripts.arn}/",
      ]
    }]
  })
}

resource "aws_iam_role_policy_attachment" "glue_service_role" {
  role       = aws_iam_role.glue_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSGlueServiceRole"
}

# Confirmed via `aws iam list-attached-role-policies` - this is where
# CloudWatch Logs permissions actually come from, not the inline policy.
resource "aws_iam_role_policy_attachment" "lambda_basic_execution" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role" "lambda_role" {
  name        = "yt-pipeline-lambda-role"
  description = "Allows Lambda functions to call AWS services on your behalf."

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

# NOTE: this is the REAL deployed policy (reconstructed from terraform plan
# diffs after import), not the reference-repo guess. Sid typos below
# (S3Acces, GlueAcces, SNSAcces, AthenaAcces - all missing a trailing "s")
# are preserved on purpose because they're what's actually live - renaming
# them here would just create a needless diff/permission churn on apply.
# There's also no CloudWatch Logs statement in the real policy - if these
# Lambdas can currently write logs, that permission is probably coming from
# a separately-attached AWSLambdaBasicExecutionRole managed policy, not this
# inline one. Confirm with:
#   aws iam list-attached-role-policies --role-name yt-pipeline-lambda-role
# and add an aws_iam_role_policy_attachment resource (like glue_service_role
# above) if so.
resource "aws_iam_role_policy" "lambda_permissions" {
  name = "s3-lambda-yt-pipeline-policy" # real name confirmed via aws iam list-role-policies
  role = aws_iam_role.lambda_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "S3Acces"
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject", "s3:ListBucket", "s3:DeleteObject"]
        Resource = [
          aws_s3_bucket.bronze.arn, "${aws_s3_bucket.bronze.arn}/*",
          aws_s3_bucket.silver.arn, "${aws_s3_bucket.silver.arn}/*",
        ]
      },
      {
        Sid    = "AthenaResultsBucket"
        Effect = "Allow"
        Action = ["s3:GetBucketLocation", "s3:ListBucket", "s3:PutObject", "s3:GetObject"]
        Resource = [
          aws_s3_bucket.athena_results.arn, "${aws_s3_bucket.athena_results.arn}/*",
        ]
      },
      {
        Sid    = "GlueAcces"
        Effect = "Allow"
        Action = [
          "glue:GetTable", "glue:GetDatabase", "glue:CreateTable",
          "glue:UpdateTable", "glue:GetPartitions", "glue:CreatePartition",
          "glue:BatchCreatePartition"
        ]
        Resource = "*"
      },
      {
        Sid      = "SNSAcces"
        Effect   = "Allow"
        Action   = "sns:Publish"
        Resource = aws_sns_topic.pipeline_alerts.arn
      },
      {
        Sid    = "AthenaAcces"
        Effect = "Allow"
        Action = ["athena:StartQueryExecution", "athena:GetQueryExecution", "athena:GetQueryResults", "athena:GetWorkGroup"]
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_role" "step_functions_exec" {
  name        = "yt-pipeline-project-step-function"
  description = "Allows Step Functions to access AWS resources on your behalf."

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "states.amazonaws.com" }
    }]
  })
}

# Real policy adapted from the reference repo's yt-data-pipeline-sfn-access.json
resource "aws_iam_role_policy" "step_functions_permissions" {
  name = "yt-pipeline-sfn-access" # real name confirmed via aws iam list-role-policies
  role = aws_iam_role.step_functions_exec.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "lambda:InvokeFunction"
        Resource = "arn:aws:lambda:${var.aws_region}:${var.aws_account_id}:function:yt-pipeline-*"
      },
      {
        Effect = "Allow"
        Action = ["glue:StartJobRun", "glue:GetJobRun", "glue:GetJobRuns", "glue:BatchStopJobRun"]
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = "sns:Publish"
        Resource = aws_sns_topic.pipeline_alerts.arn # real policy uses the exact ARN, not a wildcard
      }
    ]
  })
}

# Auto-generated suffix (hese2q7w) suggests this role was created via a
# console wizard (e.g. when creating the data-quality Lambda). Its trust
# policy is very likely lambda.amazonaws.com too - confirm with:
#   aws iam get-role --role-name yt-pipeline-project-data-quality-role-hese2q7w
resource "aws_iam_role" "data_quality_role" {
  name = "yt-pipeline-project-data-quality-role-hese2q7w"
  # Auto-created by the Lambda console wizard - lives under /service-role/,
  # not the default "/". Without this, Terraform sees the path as changed
  # and plans a destroy+recreate of this role (risky - would briefly break
  # the data-quality Lambda's permissions). Confirm with:
  #   aws iam get-role --role-name yt-pipeline-project-data-quality-role-hese2q7w --query "Role.Path"
  path = "/service-role/"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}
