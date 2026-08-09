# ---------------------------------------------------------------------------
# GLUE DATABASES - matches your 3 real medallion databases
# ---------------------------------------------------------------------------

resource "aws_glue_catalog_database" "bronze_db" {
  name = "yt-pipeline-bronze-database"
}

resource "aws_glue_catalog_database" "silver_db" {
  name = "yt-pipeline-silver-database"
}

resource "aws_glue_catalog_database" "gold_db" {
  name = "yt-pipeline-gold-database"
}

# ---------------------------------------------------------------------------
# GLUE TABLES - the two tables visible in your silver database.
# TODO: after import, run `terraform plan` - the storage_descriptor columns
# below are placeholders (we can't see your real schema from the console
# screenshot). Terraform will likely show a diff here; run:
#   aws glue get-table --database-name yt-pipeline-silver-database --name clean_statistics
# and update the columns block to match exactly.
# ---------------------------------------------------------------------------

resource "aws_glue_catalog_table" "clean_reference_data" {
  name          = "clean_reference_data"
  database_name = aws_glue_catalog_database.silver_db.name
  table_type    = "EXTERNAL_TABLE"

  # The json_to_parquet Lambda writes with partition_cols=["region"]
  # (awswrangler), so the real table is partitioned by region.
  partition_keys {
    name = "region"
    type = "string"
  }

  storage_descriptor {
    # Confirmed from the Lambda code: SILVER_PATH = f"s3://{bucket}/youtube/reference_data/"
    location      = "s3://${aws_s3_bucket.silver.bucket}/youtube/reference_data/"
    input_format  = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat"

    ser_de_info {
      serialization_library = "org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe"
    }

    # Placeholder only - the Glue job (enableUpdateCatalog=True) owns the
    # real schema and updates it on every run. Terraform ignores column
    # changes below, so this value never actually matters after the first
    # apply.
    columns {
      name = "placeholder"
      type = "string"
    }
  }

  lifecycle {
    ignore_changes = [
      storage_descriptor[0].columns,
      storage_descriptor[0].parameters,
      storage_descriptor[0].compressed,
      storage_descriptor[0].number_of_buckets,
      storage_descriptor[0].ser_de_info,
      parameters,
    ]
  }
}

resource "aws_glue_catalog_table" "clean_statistics" {
  name          = "clean_statistics"
  database_name = aws_glue_catalog_database.silver_db.name
  table_type    = "EXTERNAL_TABLE"

  # bronze_to_silver_statistics.py writes with partitionKeys=["region"]
  # via the Glue DynamicFrame sink.
  partition_keys {
    name = "region"
    type = "string"
  }

  storage_descriptor {
    # Confirmed from the real Glue script: SILVER_PATH = f"s3://{bucket}/youtube/statistics/"
    location      = "s3://${aws_s3_bucket.silver.bucket}/youtube/statistics/"
    input_format  = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat"

    ser_de_info {
      serialization_library = "org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe"
    }

    # Placeholder only - the Glue job (enableUpdateCatalog=True) owns the
    # real schema and updates it on every run. Terraform ignores column
    # changes below, so this value never actually matters after the first
    # apply.
    columns {
      name = "placeholder"
      type = "string"
    }
  }

  lifecycle {
    ignore_changes = [
      storage_descriptor[0].columns,
      storage_descriptor[0].parameters,
      storage_descriptor[0].compressed,
      storage_descriptor[0].number_of_buckets,
      storage_descriptor[0].ser_de_info,
      parameters,
    ]
  }
}

# ---------------------------------------------------------------------------
# GOLD TABLES - created automatically by silver_to_gold_analytics.py via
# enableUpdateCatalog=True (same pattern as the silver tables above). These
# weren't tracked in earlier drafts at all. If they already exist in AWS
# (check with `aws glue get-tables --database-name yt-pipeline-gold-database`),
# add matching import lines to import.sh before running terraform apply, or
# Terraform will try to create duplicates and fail.
# ---------------------------------------------------------------------------

resource "aws_glue_catalog_table" "trending_analytics" {
  name          = "trending_analytics"
  database_name = aws_glue_catalog_database.gold_db.name
  table_type    = "EXTERNAL_TABLE"

  partition_keys {
    name = "region"
    type = "string"
  }

  storage_descriptor {
    location      = "s3://${aws_s3_bucket.gold.bucket}/youtube/trending_analytics/"
    input_format  = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat"

    ser_de_info {
      serialization_library = "org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe"
    }

    columns {
      name = "placeholder"
      type = "string"
    }
  }

  lifecycle {
    ignore_changes = [
      storage_descriptor[0].columns,
      storage_descriptor[0].parameters,
      storage_descriptor[0].compressed,
      storage_descriptor[0].number_of_buckets,
      storage_descriptor[0].ser_de_info,
      parameters,
    ]
  }
}

resource "aws_glue_catalog_table" "channel_analytics" {
  name          = "channel_analytics"
  database_name = aws_glue_catalog_database.gold_db.name
  table_type    = "EXTERNAL_TABLE"

  partition_keys {
    name = "region"
    type = "string"
  }

  storage_descriptor {
    location      = "s3://${aws_s3_bucket.gold.bucket}/youtube/channel_analytics/"
    input_format  = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat"

    ser_de_info {
      serialization_library = "org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe"
    }

    columns {
      name = "placeholder"
      type = "string"
    }
  }

  lifecycle {
    ignore_changes = [
      storage_descriptor[0].columns,
      storage_descriptor[0].parameters,
      storage_descriptor[0].compressed,
      storage_descriptor[0].number_of_buckets,
      storage_descriptor[0].ser_de_info,
      parameters,
    ]
  }
}

resource "aws_glue_catalog_table" "category_analytics" {
  name          = "category_analytics"
  database_name = aws_glue_catalog_database.gold_db.name
  table_type    = "EXTERNAL_TABLE"

  partition_keys {
    name = "region"
    type = "string"
  }

  storage_descriptor {
    location      = "s3://${aws_s3_bucket.gold.bucket}/youtube/category_analytics/"
    input_format  = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat"

    ser_de_info {
      serialization_library = "org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe"
    }

    columns {
      name = "placeholder"
      type = "string"
    }
  }

  lifecycle {
    ignore_changes = [
      storage_descriptor[0].columns,
      storage_descriptor[0].parameters,
      storage_descriptor[0].compressed,
      storage_descriptor[0].number_of_buckets,
      storage_descriptor[0].ser_de_info,
      parameters,
    ]
  }
}

# ---------------------------------------------------------------------------
# GLUE JOBS - matches your two real medallion transform jobs. Scripts are the
# real code from the reference repo's glue_jobs/ folder, uploaded to your
# scripts bucket by Terraform itself (so there's no dependency on the file
# already existing there under a specific name).
# TODO: worker_type / number_of_workers - confirm real values with:
#   aws glue get-job --job-name yt-pipeline-project-bronze-to-silver --query "Job.{Worker:WorkerType,Count:NumberOfWorkers}"
#   aws glue get-job --job-name yt-pipeline-project-silver-to-gold --query "Job.{Worker:WorkerType,Count:NumberOfWorkers}"
# ---------------------------------------------------------------------------

resource "aws_s3_object" "bronze_to_silver_script" {
  bucket = aws_s3_bucket.scripts.bucket
  key    = "glue_jobs/bronze_to_silver_statistics.py"
  source = "${path.module}/glue_scripts/bronze_to_silver.py"
  etag   = filemd5("${path.module}/glue_scripts/bronze_to_silver.py")
}

resource "aws_s3_object" "silver_to_gold_script" {
  bucket = aws_s3_bucket.scripts.bucket
  key    = "glue_jobs/silver_to_gold_analytics.py"
  source = "${path.module}/glue_scripts/silver_to_gold.py"
  etag   = filemd5("${path.module}/glue_scripts/silver_to_gold.py")
}

resource "aws_glue_job" "bronze_to_silver" {
  name     = "yt-pipeline-project-bronze-to-silver"
  role_arn = aws_iam_role.glue_role.arn

  command {
    name = "glueetl"
    # Real location is in Glue's own auto-managed assets bucket, not your
    # scripts bucket (confirmed via `aws glue get-job`). The aws_s3_object
    # upload above still runs (keeps a copy of the script in your scripts
    # bucket), but the job itself points here to match what's really
    # deployed - don't rewire this to the scripts bucket path or Terraform
    # will try to move the job's script location on apply.
    script_location = "s3://aws-glue-assets-249123960176-ap-south-1/scripts/yt-pipeline-project-bronze-to-silver.py"
    python_version  = "3"
  }

  glue_version      = "5.1"
  worker_type       = "G.1X"
  number_of_workers = 2
  timeout           = 480
  execution_class   = "STANDARD"

  # Full real set from `aws glue get-job` - includes the observability flags
  # Glue's console adds automatically. Leaving any of these out makes
  # Terraform want to remove them from AWS on the next apply.
  default_arguments = {
    "--job-language"                     = "python"
    "--job-bookmark-option"              = "job-bookmark-disable"
    "--enable-glue-datacatalog"          = "true"
    "--enable-metrics"                   = "true"
    "--enable-spark-ui"                  = "true"
    "--enable-job-insights"               = "true"
    "--enable-observability-metrics"     = "true"
    "--enable-continuous-cloudwatch-log" = "true"
    "--TempDir"                          = "s3://aws-glue-assets-249123960176-ap-south-1/temporary/"
    "--spark-event-logs-path"            = "s3://aws-glue-assets-249123960176-ap-south-1/sparkHistoryLogs/"
    "--bronze_database"                  = "yt-pipeline-bronze-database"
    "--bronze_table"                     = "raw_statistics"
    "--silver_bucket"                    = "yt-pipeline-project-silver-bucket"
    "--silver_database"                  = "yt-pipeline-silver-database"
    "--silver_table"                     = "clean_statistics"
    "--conf"                             = "spark.eventLog.rolling.enabled=true --conf spark.sql.catalog.glue_catalog.glue.skip-name-validation=true"
  }
}

resource "aws_glue_job" "silver_to_gold" {
  name     = "yt-pipeline-project-silver-to-gold"
  role_arn = aws_iam_role.glue_role.arn

  command {
    name = "glueetl"
    # Same as bronze_to_silver - real script lives in Glue's own assets
    # bucket, not the scripts bucket.
    script_location = "s3://aws-glue-assets-249123960176-ap-south-1/scripts/yt-pipeline-project-silver-to-gold.py"
    python_version  = "3"
  }

  glue_version      = "5.1"
  worker_type       = "G.1X"
  number_of_workers = 10 # confirmed via `aws glue get-job` - was wrongly assumed 2
  timeout           = 480
  execution_class   = "STANDARD"

  default_arguments = {
    "--job-language"                     = "python"
    "--job-bookmark-option"              = "job-bookmark-disable"
    "--enable-glue-datacatalog"          = "true"
    "--enable-metrics"                   = "true"
    "--enable-spark-ui"                  = "true"
    "--enable-job-insights"               = "true"
    "--enable-observability-metrics"     = "true"
    "--enable-continuous-cloudwatch-log" = "true"
    "--TempDir"                          = "s3://aws-glue-assets-249123960176-ap-south-1/temporary/"
    "--spark-event-logs-path"            = "s3://aws-glue-assets-249123960176-ap-south-1/sparkHistoryLogs/"
    "--silver_database"                  = "yt-pipeline-silver-database"
    "--gold_bucket"                      = "yt-pipeline-project-gold-bucket"
    "--gold_database"                    = "yt-pipeline-gold-database"
    "--conf"                             = "spark.eventLog.rolling.enabled=true --conf spark.sql.catalog.glue_catalog.glue.skip-name-validation=true"
  }
}

# ---------------------------------------------------------------------------
# GLUE CRAWLER - real name confirmed via `aws glue get-crawlers`.
# Not imported yet - add this line to import.sh if you want Terraform to
# manage it:
#   terraform import aws_glue_crawler.bronze_crawler yt-pipeline-project-bronze-crawler
# ---------------------------------------------------------------------------

resource "aws_glue_crawler" "bronze_crawler" {
  name          = "yt-pipeline-project-bronze-crawler"
  role          = aws_iam_role.glue_role.arn
  database_name = aws_glue_catalog_database.bronze_db.name

  # Real crawler scans two separate prefixes (confirmed via terraform plan
  # after import), not the whole bucket root.
  s3_target {
    path = "s3://${aws_s3_bucket.bronze.bucket}/youtube/raw_statistics_reference_data/"
  }
  s3_target {
    path = "s3://${aws_s3_bucket.bronze.bucket}/youtube/raw_statistics/"
  }

  configuration = jsonencode({
    Version              = 1.0
    CreatePartitionIndex = true
  })
}
