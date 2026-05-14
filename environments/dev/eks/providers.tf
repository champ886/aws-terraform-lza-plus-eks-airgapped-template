# -----------------------------------------------
# WORKLOAD ACCOUNT PROVIDER
# Do NOT pre-assume this role in your shell
# before running terraform apply — double
# assumption causes AccessDenied
# -----------------------------------------------
provider "aws" {
  alias  = "workload"
  region = "<AWS_REGION>"

  assume_role {
    role_arn = "arn:aws:iam::<WORKLOAD_ACCOUNT_ID>:role/OrganizationAccountAccessRole"
  }
}

# -----------------------------------------------
# HELM PROVIDER
# kubernetes block is correct syntax for v2
# v3 broke this block syntax — pin to v2
# -----------------------------------------------
provider "helm" {
  kubernetes {
    host                   = module.eks.cluster_endpoint
    cluster_ca_certificate = base64decode(module.eks.cluster_ca_certificate)

    exec {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args = [
        "eks",
        "get-token",
        "--cluster-name", "<CLUSTER_NAME>",
        "--region",       "<AWS_REGION>",
        "--role-arn",     "arn:aws:iam::<WORKLOAD_ACCOUNT_ID>:role/OrganizationAccountAccessRole",
      ]
    }
  }
}

# -----------------------------------------------
# KUBERNETES PROVIDER
# -----------------------------------------------
provider "kubernetes" {
  host                   = module.eks.cluster_endpoint
  cluster_ca_certificate = base64decode(module.eks.cluster_ca_certificate)

  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args = [
      "eks",
      "get-token",
      "--cluster-name", "<CLUSTER_NAME>",
      "--region",       "<AWS_REGION>",
      "--role-arn",     "arn:aws:iam::<WORKLOAD_ACCOUNT_ID>:role/OrganizationAccountAccessRole",
    ]
  }
}

# -----------------------------------------------
# KUBECTL PROVIDER
# gavinbunney/kubectl — defers CRD validation
# to apply time, not plan time
# Required for Argo CD Application manifest
# -----------------------------------------------
provider "kubectl" {
  host                   = module.eks.cluster_endpoint
  cluster_ca_certificate = base64decode(module.eks.cluster_ca_certificate)
  load_config_file       = false

  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args = [
      "eks",
      "get-token",
      "--cluster-name", "<CLUSTER_NAME>",
      "--region",       "<AWS_REGION>",
      "--role-arn",     "arn:aws:iam::<WORKLOAD_ACCOUNT_ID>:role/OrganizationAccountAccessRole",
    ]
  }
}
