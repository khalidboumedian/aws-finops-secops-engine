variable "aws_region" {
  description = "AWS Region für alle Ressourcen"
  type        = string
  default     = "eu-central-1"
}

variable "alert_email" {
  description = "E-Mail-Adresse für FinOps- und SecOps-Alarme"
  type        = string
}
