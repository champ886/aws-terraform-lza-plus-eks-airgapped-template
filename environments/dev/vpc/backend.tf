# -----------------------------------------------
# TERRAFORM STATE — VPC
# State stored in S3 in the management account
# Accessed via cross-account role assumption
# -----------------------------------------------
terraform {
  backend "s3" {
    bucket       = "<TF_STATE_BUCKET>"
    key          = "<TF_STATE_KEY_PREFIX>/dev/vpc/terraform.tfstate"
    region       = "<AWS_REGION>"
    encrypt      = true
    use_lockfile = true

    assume_role = {
      role_arn = "arn:aws:iam::<MANAGEMENT_ACCOUNT_ID>:role/TerraformStateRole"
    }
  }
}
