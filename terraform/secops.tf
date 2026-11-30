# Aktuelle AWS Account-ID abrufen (für weltweit eindeutige S3-Bucket-Namen)
data "aws_caller_identity" "current" {}

# 1. Python-Skript automatisch als ZIP-Archiv verpacken (AWS Lambda braucht ein ZIP)
data "archive_file" "secops_zip" {
  type        = "zip"
  source_file = "${path.module}/../lambda/secops/remediate_sg.py"
  output_path = "${path.module}/../lambda/secops/remediate_sg.zip"
}

# 2. Die AWS Lambda-Funktion selbst
resource "aws_lambda_function" "secops_remediate" {
  function_name    = "secops-close-port-22"
  role             = aws_iam_role.secops_lambda_role.arn
  handler          = "remediate_sg.lambda_handler"
  runtime          = "python3.12"
  filename         = data.archive_file.secops_zip.output_path
  source_code_hash = data.archive_file.secops_zip.output_base64sha256
  timeout          = 15

  # Hier übergeben wir die SNS-Adresse sauber als Umgebungsvariable an Python
  environment {
    variables = {
      SNS_TOPIC_ARN = aws_sns_topic.alerts.arn
    }
  }
}

# 3. S3-Bucket & CloudTrail (damit Änderungen an Firewalls zuverlässig an EventBridge gehen)
resource "aws_s3_bucket" "cloudtrail_logs" {
  bucket        = "secops-cloudtrail-logs-${data.aws_caller_identity.current.account_id}"
  force_destroy = true # Erlaubt später sauberes Aufräumen per terraform destroy
}

resource "aws_s3_bucket_policy" "cloudtrail_policy" {
  bucket = aws_s3_bucket.cloudtrail_logs.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AWSCloudTrailAclCheck"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:GetBucketAcl"
        Resource  = aws_s3_bucket.cloudtrail_logs.arn
      },
      {
        Sid       = "AWSCloudTrailWrite"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "${aws_s3_bucket.cloudtrail_logs.arn}/AWSLogs/${data.aws_caller_identity.current.account_id}/*"
        Condition = {
          StringEquals = {
            "s3:x-amz-acl" = "bucket-owner-full-control"
          }
        }
      }
    ]
  })
}

resource "aws_cloudtrail" "secops_trail" {
  name                          = "secops-audit-trail"
  s3_bucket_name                = aws_s3_bucket.cloudtrail_logs.id
  include_global_service_events = false
  is_multi_region_trail         = false

  depends_on = [aws_s3_bucket_policy.cloudtrail_policy]
}

# 4. EventBridge-Regel: Reagiert nur, wenn jemand eine neue Firewall-Regel hinzufügt
resource "aws_cloudwatch_event_rule" "sg_ingress_rule" {
  name        = "detect-sg-ingress-change"
  description = "Erkennt neue Inbound-Regeln in EC2 Security Groups"

  event_pattern = jsonencode({
    source      = ["aws.ec2"]
    detail-type = ["AWS API Call via CloudTrail"]
    detail = {
      eventSource = ["ec2.amazonaws.com"]
      eventName   = ["AuthorizeSecurityGroupIngress"]
    }
  })
}

# EventBridge mit unserer Lambda-Funktion als Ziel verbinden
resource "aws_cloudwatch_event_target" "trigger_lambda" {
  rule      = aws_cloudwatch_event_rule.sg_ingress_rule.name
  target_id = "SecOpsRemediationLambda"
  arn       = aws_lambda_function.secops_remediate.arn
}

# Lambda erlauben, von EventBridge gestartet zu werden
resource "aws_lambda_permission" "allow_eventbridge" {
  statement_id  = "AllowExecutionFromEventBridge"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.secops_remediate.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.sg_ingress_rule.arn
}