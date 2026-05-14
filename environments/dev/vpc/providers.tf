# -----------------------------------------------
# WORKLOAD ACCOUNT PROVIDER
# Assumes OrganizationAccountAccessRole in the
# workload account — do NOT pre-assume this role
# in your shell before running terraform apply
# Double assumption causes AccessDenied
# -----------------------------------------------
provider "aws" {
  alias  = "workload"
  region = var.aws_region

  assume_role {
    role_arn = "arn:aws:iam::<WORKLOAD_ACCOUNT_ID>:role/OrganizationAccountAccessRole"
  }
}
