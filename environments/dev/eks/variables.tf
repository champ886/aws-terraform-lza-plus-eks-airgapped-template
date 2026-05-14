# -----------------------------------------------
# Replace all <PLACEHOLDER> values before running
# See SETUP.md for full instructions
# -----------------------------------------------

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "<AWS_REGION>"
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "dev"
}

variable "workload_account_id" {
  description = "Workload AWS account ID"
  type        = string
  default     = "<WORKLOAD_ACCOUNT_ID>"
}

variable "docker_hub_username" {
  description = "Docker Hub username for ECR pull through cache"
  type        = string
  default     = ""
}

variable "docker_hub_token" {
  description = "Docker Hub access token for ECR pull through cache"
  type        = string
  sensitive   = true
  default     = ""
}
