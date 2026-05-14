# -----------------------------------------------
# TERRAFORM STATE ROLE
# Deploy this in your management account once
# before running any other Terraform in this repo
#
# This role allows child account Terraform runs
# to read and write state in the management
# account S3 bucket
# -----------------------------------------------
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

resource "aws_iam_role" "terraform_state" {
  name = "TerraformStateRole"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::<WORKLOAD_ACCOUNT_ID>:root" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = {
    ManagedBy = "Terraform"
  }
}

resource "aws_iam_role_policy" "terraform_state" {
  name = "TerraformStateAccess"
  role = aws_iam_role.terraform_state.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket",
        ]
        Resource = [
          "arn:aws:s3:::<TF_STATE_BUCKET>",
          "arn:aws:s3:::<TF_STATE_BUCKET>/*",
        ]
      }
    ]
  })
}
