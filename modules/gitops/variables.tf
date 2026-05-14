variable "environment" {
  description = "Environment name — used in labels and ECR repo path"
  type        = string
  default     = "dev"
}

variable "aws_account_id" {
  description = "AWS account ID — used to build ECR registry URL"
  type        = string
}

variable "aws_region" {
  description = "AWS region — used to build ECR registry URL"
  type        = string
}
