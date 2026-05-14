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

variable "workload_vpc_cidr" {
  description = "CIDR block for workload VPC"
  type        = string
  default     = "<VPC_CIDR>"
}

variable "workload_public_subnet_cidrs" {
  description = "Public subnet CIDR blocks — one per AZ"
  type        = list(string)
  default     = ["<PUBLIC_SUBNET_1_CIDR>", "<PUBLIC_SUBNET_2_CIDR>"]
}

variable "workload_private_subnet_cidrs" {
  description = "Private subnet CIDR blocks — one per AZ"
  type        = list(string)
  default     = ["<PRIVATE_SUBNET_1_CIDR>", "<PRIVATE_SUBNET_2_CIDR>"]
}

variable "availability_zones" {
  description = "Availability zones — must match number of subnet CIDRs"
  type        = list(string)
  default     = ["<AZ_1>", "<AZ_2>"]
}
