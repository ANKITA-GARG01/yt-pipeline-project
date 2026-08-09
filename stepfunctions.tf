# ---------------------------------------------------------------------------
# STEP FUNCTIONS - orchestration logic adapted from the reference repo
# (darshilparmar/youtube-data-piepline-aws-s3-lambda-glue-athena-stepfunction),
# with function/job/topic names swapped for your real deployed resources.
# ---------------------------------------------------------------------------

resource "aws_sfn_state_machine" "pipeline" {
  name     = "yt-pipeline-project-orchestration"
  role_arn = aws_iam_role.step_functions_exec.arn

  # Adapted from the reference repo's step_functions/pipeline_orchestation.json,
  # with function/job/topic names swapped for your real resources. Verify this
  # matches your actual state machine with:
  #   aws stepfunctions describe-state-machine --state-machine-arn <arn> --query definition --output text
  # and adjust if your version differs.
  definition = jsonencode({
    # The real definition shows a "ù" character where a dash should be
    # (e.g. "Pipeline ù Full orchestration") - almost certainly a Windows
    # terminal codepage display glitch for an em/en dash, not a real "ù" in
    # the JSON. Using a plain hyphen here is functionally identical -
    # Comment fields are metadata only and don't affect execution, so this
    # causes at most cosmetic terraform plan noise, never a real problem.
    Comment = "YouTube Data Pipeline - full orchestration via Step Functions. Replaces manual execution of individual jobs."
    StartAt = "IngestFromYouTubeAPI"
    States = {
      IngestFromYouTubeAPI = {
        Type     = "Task"
        Resource = "arn:aws:states:::lambda:invoke"
        Parameters = {
          FunctionName = aws_lambda_function.ingest.arn
          Payload = {
            "triggered_by"  = "step_functions"
            "execution_id.$" = "$$.Execution.Id"
          }
        }
        ResultPath = "$.ingestion_result"
        Retry = [{
          ErrorEquals   = ["Lambda.ServiceException", "Lambda.TooManyRequestsException"]
          IntervalSeconds = 30
          MaxAttempts   = 3
          BackoffRate   = 2
        }]
        Catch = [{
          ErrorEquals = ["States.ALL"]
          Next        = "NotifyIngestionFailure"
          ResultPath  = "$.error"
        }]
        Next = "WaitForS3Consistency"
      }

      WaitForS3Consistency = {
        Type    = "Wait"
        Seconds = 10
        Comment = "Brief wait to ensure S3 eventual consistency for newly written objects"
        Next    = "ProcessInParallel"
      }

      ProcessInParallel = {
        Type    = "Parallel"
        Comment = "Run reference data transform and statistics ETL in parallel"
        Branches = [
          {
            StartAt = "TransformReferenceData"
            States = {
              TransformReferenceData = {
                Type     = "Task"
                Resource = "arn:aws:states:::lambda:invoke"
                Parameters = {
                  FunctionName = aws_lambda_function.json_to_parquet.arn
                  Payload      = { "triggered_by" = "step_functions" }
                }
                ResultPath = "$.reference_result"
                Retry = [{
                  ErrorEquals     = ["States.ALL"]
                  IntervalSeconds = 15
                  MaxAttempts     = 2
                  BackoffRate     = 2
                }]
                End = true
              }
            }
          },
          {
            StartAt = "RunBronzeToSilverGlueJob"
            States = {
              RunBronzeToSilverGlueJob = {
                Type     = "Task"
                Resource = "arn:aws:states:::glue:startJobRun.sync"
                Parameters = {
                  JobName = aws_glue_job.bronze_to_silver.name
                  Arguments = {
                    "--bronze_database" = aws_glue_catalog_database.bronze_db.name
                    "--bronze_table"    = "raw_statistics" # confirmed real value via describe-state-machine
                    "--silver_bucket"   = aws_s3_bucket.silver.bucket
                    "--silver_database" = aws_glue_catalog_database.silver_db.name
                    "--silver_table"    = "clean_statistics"
                  }
                }
                ResultPath = "$.glue_bronze_silver_result"
                Retry = [{
                  ErrorEquals     = ["States.ALL"]
                  IntervalSeconds = 60
                  MaxAttempts     = 2
                  BackoffRate     = 2
                }]
                End = true
              }
            }
          }
        ]
        ResultPath = "$.parallel_results"
        Catch = [{
          ErrorEquals = ["States.ALL"]
          Next        = "NotifyTransformFailure"
          ResultPath  = "$.error"
        }]
        Next = "RunDataQualityChecks"
      }

      RunDataQualityChecks = {
        Type     = "Task"
        Resource = "arn:aws:states:::lambda:invoke"
        Parameters = {
          FunctionName = aws_lambda_function.data_quality.arn
          Payload = {
            layer    = "silver"
            database = aws_glue_catalog_database.silver_db.name
            tables   = ["clean_statistics", "clean_reference_data"]
          }
        }
        ResultPath = "$.dq_result"
        Retry = [{
          ErrorEquals     = ["States.ALL"]
          IntervalSeconds = 15
          MaxAttempts     = 2
          BackoffRate     = 2
        }]
        Next = "EvaluateDataQuality"
      }

      EvaluateDataQuality = {
        Type = "Choice"
        Choices = [{
          Variable     = "$.dq_result.Payload.quality_passed"
          BooleanEquals = true
          Next         = "RunSilverToGoldGlueJob"
        }]
        Default = "NotifyDQFailure"
      }

      RunSilverToGoldGlueJob = {
        Type     = "Task"
        Resource = "arn:aws:states:::glue:startJobRun.sync"
        Parameters = {
          JobName = aws_glue_job.silver_to_gold.name
          Arguments = {
            "--silver_database" = aws_glue_catalog_database.silver_db.name
            "--gold_bucket"     = aws_s3_bucket.gold.bucket
            "--gold_database"   = aws_glue_catalog_database.gold_db.name
          }
        }
        ResultPath = "$.glue_gold_result"
        Retry = [{
          ErrorEquals     = ["States.ALL"]
          IntervalSeconds = 60
          MaxAttempts     = 2
          BackoffRate     = 2
        }]
        Catch = [{
          ErrorEquals = ["States.ALL"]
          Next        = "NotifyGoldFailure"
          ResultPath  = "$.error"
        }]
        Next = "NotifySuccess"
      }

      NotifySuccess = {
        Type     = "Task"
        Resource = "arn:aws:states:::sns:publish"
        Parameters = {
          TopicArn = aws_sns_topic.pipeline_alerts.arn
          Subject  = "[YT Pipeline] Pipeline completed successfully"
          "Message.$" = "States.Format('Pipeline run {} completed. All layers updated.', $$.Execution.Id)"
        }
        End = true
      }

      NotifyIngestionFailure = {
        Type     = "Task"
        Resource = "arn:aws:states:::sns:publish"
        Parameters = {
          TopicArn    = aws_sns_topic.pipeline_alerts.arn
          Subject     = "[YT Pipeline] FAILURE - Ingestion step failed"
          "Message.$" = "States.JsonToString($.error)"
        }
        End = true
      }

      NotifyTransformFailure = {
        Type     = "Task"
        Resource = "arn:aws:states:::sns:publish"
        Parameters = {
          TopicArn    = aws_sns_topic.pipeline_alerts.arn
          Subject     = "[YT Pipeline] FAILURE - Transform step failed"
          "Message.$" = "States.JsonToString($.error)"
        }
        End = true
      }

      NotifyDQFailure = {
        Type     = "Task"
        Resource = "arn:aws:states:::sns:publish"
        Parameters = {
          TopicArn    = aws_sns_topic.pipeline_alerts.arn
          Subject     = "[YT Pipeline] WARNING - Data quality checks failed"
          "Message.$" = "States.JsonToString($.dq_result)"
        }
        End = true
      }

      NotifyGoldFailure = {
        Type     = "Task"
        Resource = "arn:aws:states:::sns:publish"
        Parameters = {
          TopicArn    = aws_sns_topic.pipeline_alerts.arn
          Subject     = "[YT Pipeline] FAILURE - Gold aggregation failed"
          "Message.$" = "States.JsonToString($.error)"
        }
        End = true
      }
    }
  })
}
