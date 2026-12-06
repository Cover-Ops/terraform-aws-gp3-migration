# CoverOps Marketplace kit: gp2 to gp3 migration report.
# Every Monday an email lists the gp2 EBS volumes and what each would save as gp3 (gp3 is about 20%
# cheaper per GB at the same or better baseline performance). Report only by default: volumes are
# converted only with modify_volumes = true, and never ones tagged with skip_tag_key. Apache 2.0.

data "aws_caller_identity" "this" {}
data "aws_partition" "this" {}
data "aws_region" "this" {}

locals {
  tags = merge(var.extra_tags, {
    Project     = var.project
    Environment = var.environment
    Owner       = var.owner
    CostCentre  = var.cost_centre
    ManagedBy   = "terraform"
    Kit         = "coverops/aws-gp3-migration"
  })
  name    = "${var.project}-${var.environment}-gp3-migration"
  regions = length(var.regions) > 0 ? var.regions : [data.aws_region.this.region]
}

resource "aws_sns_topic" "report" {
  name = local.name
  tags = local.tags
}

resource "aws_sns_topic_subscription" "email" {
  for_each  = toset(var.report_emails)
  topic_arn = aws_sns_topic.report.arn
  protocol  = "email"
  endpoint  = each.value
}

data "archive_file" "fn" {
  type        = "zip"
  source_file = "${path.module}/gp3report.py"
  output_path = "${path.root}/.terraform/gp3report.zip"
}

resource "aws_cloudwatch_log_group" "fn" {
  name              = "/aws/lambda/${local.name}"
  retention_in_days = 30
  tags              = local.tags
}

data "aws_iam_policy_document" "fn_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "fn" {
  name               = local.name
  assume_role_policy = data.aws_iam_policy_document.fn_trust.json
  tags               = local.tags
}

data "aws_iam_policy_document" "fn" {
  statement {
    sid       = "ReadOnly"
    actions   = ["ec2:DescribeVolumes"]
    resources = ["*"]
  }

  # Only when you opt in, and never a volume carrying the skip tag.
  dynamic "statement" {
    for_each = var.modify_volumes ? [1] : []
    content {
      sid       = "ConvertToGp3"
      actions   = ["ec2:ModifyVolume"]
      resources = ["arn:${data.aws_partition.this.partition}:ec2:*:${data.aws_caller_identity.this.account_id}:volume/*"]
      condition {
        test     = "Null"
        variable = "aws:ResourceTag/${var.skip_tag_key}"
        values   = ["true"]
      }
    }
  }

  statement {
    sid       = "SendReport"
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.report.arn]
  }

  statement {
    sid       = "OwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.fn.arn}:*"]
  }
}

resource "aws_iam_role_policy" "fn" {
  name   = "gp3-migration"
  role   = aws_iam_role.fn.id
  policy = data.aws_iam_policy_document.fn.json
}

resource "aws_lambda_function" "fn" {
  function_name    = local.name
  role             = aws_iam_role.fn.arn
  runtime          = "python3.13"
  architectures    = ["arm64"]
  handler          = "gp3report.handler"
  filename         = data.archive_file.fn.output_path
  source_code_hash = data.archive_file.fn.output_base64sha256
  memory_size      = 128
  timeout          = 300

  environment {
    variables = {
      TOPIC_ARN = aws_sns_topic.report.arn
      REGIONS   = join(",", local.regions)
      MODIFY    = tostring(var.modify_volumes)
      SKIP_TAG  = var.skip_tag_key
      GP2_GB    = tostring(var.prices_usd.gp2_gb)
      GP3_GB    = tostring(var.prices_usd.gp3_gb)
      GP3_IOPS  = tostring(var.prices_usd.gp3_iops)
      GP3_MBPS  = tostring(var.prices_usd.gp3_mbps)
      USD_INR   = tostring(var.usd_to_inr)
    }
  }

  tags       = local.tags
  depends_on = [aws_cloudwatch_log_group.fn, aws_iam_role_policy.fn]
}

data "aws_iam_policy_document" "scheduler_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["scheduler.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.this.account_id]
    }
  }
}

resource "aws_iam_role" "scheduler" {
  name               = "${local.name}-scheduler"
  assume_role_policy = data.aws_iam_policy_document.scheduler_trust.json
  tags               = local.tags
}

resource "aws_iam_role_policy" "scheduler" {
  name = "invoke"
  role = aws_iam_role.scheduler.id
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "lambda:InvokeFunction", Resource = aws_lambda_function.fn.arn }]
  })
}

# Schedules cannot carry tags; their group can.
resource "aws_scheduler_schedule_group" "this" {
  name = local.name
  tags = local.tags
}

resource "aws_scheduler_schedule" "weekly" {
  name                         = "weekly"
  group_name                   = aws_scheduler_schedule_group.this.name
  schedule_expression          = var.schedule
  schedule_expression_timezone = "Asia/Kolkata"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = aws_lambda_function.fn.arn
    role_arn = aws_iam_role.scheduler.arn
    retry_policy {
      maximum_event_age_in_seconds = 3600
      maximum_retry_attempts       = 2
    }
  }
}
