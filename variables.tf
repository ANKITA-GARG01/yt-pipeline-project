variable "aws_region" {
  default = "ap-south-1"
}

variable "aws_account_id" {
  default = "249123960176"
}

variable "notification_email" {
  description = "Email for SNS pipeline alerts"
  type        = string
  default     = "ankitagarg327@gmail.com"
}
