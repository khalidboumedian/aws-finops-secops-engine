# aws-finops-secops-engine

# AWS Event-Driven SecOps & Automated FinOps Engine

Serverless cloud governance engine on **AWS (`eu-central-1`)**, fully provisioned with **Terraform (IaC)** and **Python (`boto3`)**. It combines real-time security auto-remediation with scheduled daily cost optimization alerts.

## Architecture Overview

### 1. Real-Time SecOps Auto-Remediation
* **Trigger:** `AWS CloudTrail` logs EC2 API activity $\rightarrow$ `Amazon EventBridge` filters specifically for `AuthorizeSecurityGroupIngress`.
* **Action:** `AWS Lambda` (`secops-close-port-22`) inspects the modified Security Group and immediately revokes any inbound SSH rule (`Port 22`) open to the public internet (`0.0.0.0/0` or `::/0`).
* **Alerting:** Publishes an incident notification via `Amazon SNS`.

### 2. Scheduled FinOps Cost Guard
* **Trigger:** `Amazon EventBridge` scheduled rule (`rate(1 day)`).
* **Action:** `AWS Lambda` (`finops-cost-guard`) scans for unattached EBS volumes (`status = available`) and unassociated Elastic IPs, calculates estimated monthly waste, and sends a daily report without destructive auto-deletion.
* **Alerting:** Publishes a cost report via `Amazon SNS`.

## Security & Best Practices
* **IAM Least Privilege:** Separate execution roles for SecOps and FinOps Lambda functions with strictly scoped EC2, CloudWatch Logs, and SNS permissions.
* **Infrastructure as Code:** Reproducible modular Terraform configuration (`providers.tf`, `iam.tf`, `sns.tf`, `secops.tf`, `finops.tf`, `variables.tf`, `outputs.tf`).
* **Zero Hardcoded Secrets:** Account IDs and SNS Topic ARNs are dynamically injected via Terraform data sources and Lambda environment variables.

## Project Structure

```text
aws-finops-secops-engine/
├── lambda/
│   ├── secops/
│   │   └── remediate_sg.py      # Real-time Port 22 auto-remediation
│   └── finops/
│       └── cost_guard.py        # Daily unused EBS & EIP scanner
└── terraform/
    ├── providers.tf             # AWS & Archive providers (eu-central-1)
    ├── variables.tf             # Input variables (region, alert_email)
    ├── iam.tf                   # Least-privilege IAM roles & policies
    ├── sns.tf                   # SNS alert topic & email subscription
    ├── secops.tf                # CloudTrail, S3 bucket, EventBridge rule & SecOps Lambda
    ├── finops.tf                # Daily EventBridge schedule & FinOps Lambda
    └── outputs.tf               # Deployed resource ARNs & names