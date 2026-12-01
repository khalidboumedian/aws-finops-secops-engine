data "archive_file" "finops_zip" {
  type        = "zip"
  source_file = "${path.module}/../lambda/finops/cost_guard.py"
  output_path = "${path.module}/../lambda/finops/cost_guard.zip"
  
}
resource "aws_lambda_function" "finops_cost_guard" {
    function_name    = "finops-cost-guard"
    role             = aws_iam_role.finops_lambda_role.arn
    handler          = "cost_guard.lambda_handler"
    runtime          = "python3.12"
    filename         = data.archive_file.finops_zip.output_path
    source_code_hash = data.archive_file.finops_zip.output_base64sha256
    timeout          = 30
    
    # Hier übergeben wir die SNS-Adresse sauber als Umgebungsvariable an Python
    environment {
        variables = {
        SNS_TOPIC_ARN = aws_sns_topic.alerts.arn
        }
    }
}
resource "aws_cloudwatch_event_rule" "daily_finops_check" {
  name                = "daily-finops-cost-check"
  description         = "Prüft täglich ungenutzte EBS-Volumes und Elastic IPs"
  schedule_expression = "rate(1 day)"
}

resource "aws_cloudwatch_event_target" "trigger_finops_lambda" {
  rule      = aws_cloudwatch_event_rule.daily_finops_check.name
  target_id = "FinOpsCostGuardLambda"
  arn       = aws_lambda_function.finops_cost_guard.arn
}

resource "aws_lambda_permission" "allow_eventbridge_finops" {
  statement_id  = "AllowExecutionFromEventBridgeFinops"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.finops_cost_guard.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.daily_finops_check.arn
}