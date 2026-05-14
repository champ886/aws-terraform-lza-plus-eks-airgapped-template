#!/bin/bash
# -----------------------------------------------
# aws-terraform-lza-plus-eks-airgapped-template
# Run this script from inside the cloned repo
# directory after creating the empty repo on GitHub
# -----------------------------------------------

set -e

# Create directory structure
mkdir -p environments/dev/vpc
mkdir -p environments/dev/eks
mkdir -p modules/vpc
mkdir -p modules/vpc-endpoints
mkdir -p modules/ecr-pull-through
mkdir -p modules/eks
mkdir -p modules/eks-addons
mkdir -p modules/alb-controller
mkdir -p modules/gitops
mkdir -p modules/github-actions-role
mkdir -p modules/terraform-state-role
mkdir -p gitops/apps/dev/sample-app
mkdir -p gitops/apps/dev/postgresql
mkdir -p .github/workflows

# -----------------------------------------------
# .gitignore
# -----------------------------------------------
cat > .gitignore <<'EOF'
# Terraform
*.tfvars
*.tfvars.json
.terraform/
.terraform.lock.hcl
terraform.tfstate
terraform.tfstate.backup
crash.log
override.tf
override.tf.json

# Credentials
*.pem
*.key
.env
EOF

# -----------------------------------------------
# environments/dev/vpc/backend.tf
# -----------------------------------------------
cat > environments/dev/vpc/backend.tf <<'EOF'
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
EOF

# -----------------------------------------------
# environments/dev/vpc/providers.tf
# -----------------------------------------------
cat > environments/dev/vpc/providers.tf <<'EOF'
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
EOF

# -----------------------------------------------
# environments/dev/vpc/variables.tf
# -----------------------------------------------
cat > environments/dev/vpc/variables.tf <<'EOF'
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
EOF

# -----------------------------------------------
# environments/dev/vpc/terraform.tfvars.example
# (example file — copy to terraform.tfvars and fill in)
# -----------------------------------------------
cat > environments/dev/vpc/terraform.tfvars.example <<'EOF'
# -----------------------------------------------
# Copy this file to terraform.tfvars and fill in
# your values. Never commit terraform.tfvars to
# version control.
# -----------------------------------------------
aws_region                    = "<AWS_REGION>"
environment                   = "dev"
workload_account_id           = "<WORKLOAD_ACCOUNT_ID>"
workload_vpc_cidr             = "<VPC_CIDR>"
workload_public_subnet_cidrs  = ["<PUBLIC_SUBNET_1_CIDR>", "<PUBLIC_SUBNET_2_CIDR>"]
workload_private_subnet_cidrs = ["<PRIVATE_SUBNET_1_CIDR>", "<PRIVATE_SUBNET_2_CIDR>"]
availability_zones            = ["<AZ_1>", "<AZ_2>"]
EOF

# -----------------------------------------------
# environments/dev/vpc/versions.tf
# -----------------------------------------------
cat > environments/dev/vpc/versions.tf <<'EOF'
terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}
EOF

# -----------------------------------------------
# environments/dev/vpc/main.tf
# -----------------------------------------------
cat > environments/dev/vpc/main.tf <<'EOF'
# -----------------------------------------------
# DEV WORKLOAD VPC
# Creates VPC, public/private subnets, route
# tables, internet gateway, and EKS subnet tags
# -----------------------------------------------
module "vpc_workload" {
  source = "../../../modules/vpc"

  providers = {
    aws = aws.workload
  }

  environment          = var.environment
  account_name         = "workload"
  vpc_cidr             = var.workload_vpc_cidr
  public_subnet_cidrs  = var.workload_public_subnet_cidrs
  private_subnet_cidrs = var.workload_private_subnet_cidrs
  availability_zones   = var.availability_zones
  cluster_name         = "<CLUSTER_NAME>"
}

# -----------------------------------------------
# VPC ENDPOINTS
# Replaces NAT Gateway for private subnet egress
# to AWS APIs — required for:
#   - Node bootstrap (ec2 endpoint)
#   - Image pulls (ecr.api, ecr.dkr, s3)
#   - IRSA (sts)
#   - ALB provisioning (elasticloadbalancing, wafv2)
#   - Cluster Autoscaler (autoscaling)
# -----------------------------------------------
module "vpc_endpoints_workload" {
  source = "../../../modules/vpc-endpoints"

  providers = {
    aws = aws.workload
  }

  environment             = var.environment
  name                    = "workload"
  region                  = var.aws_region
  vpc_id                  = module.vpc_workload.vpc_id
  vpc_cidr                = var.workload_vpc_cidr
  private_subnet_ids      = module.vpc_workload.private_subnet_ids
  private_route_table_ids = module.vpc_workload.private_route_table_ids

  depends_on = [module.vpc_workload]
}
EOF

# -----------------------------------------------
# environments/dev/eks/backend.tf
# -----------------------------------------------
cat > environments/dev/eks/backend.tf <<'EOF'
# -----------------------------------------------
# TERRAFORM STATE — EKS
# State stored in S3 in the management account
# Accessed via cross-account role assumption
# -----------------------------------------------
terraform {
  backend "s3" {
    bucket       = "<TF_STATE_BUCKET>"
    key          = "<TF_STATE_KEY_PREFIX>/dev/eks/terraform.tfstate"
    region       = "<AWS_REGION>"
    encrypt      = true
    use_lockfile = true

    assume_role = {
      role_arn = "arn:aws:iam::<MANAGEMENT_ACCOUNT_ID>:role/TerraformStateRole"
    }
  }
}
EOF

# -----------------------------------------------
# environments/dev/eks/providers.tf
# -----------------------------------------------
cat > environments/dev/eks/providers.tf <<'EOF'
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
EOF

# -----------------------------------------------
# environments/dev/eks/versions.tf
# -----------------------------------------------
cat > environments/dev/eks/versions.tf <<'EOF'
terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.0"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
    kubectl = {
      source  = "gavinbunney/kubectl"
      version = "~> 1.14"
    }
  }
}
EOF

# -----------------------------------------------
# environments/dev/eks/variables.tf
# -----------------------------------------------
cat > environments/dev/eks/variables.tf <<'EOF'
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
EOF

# -----------------------------------------------
# environments/dev/eks/terraform.tfvars.example
# -----------------------------------------------
cat > environments/dev/eks/terraform.tfvars.example <<'EOF'
# -----------------------------------------------
# Copy this file to terraform.tfvars and fill in
# your values. Never commit terraform.tfvars to
# version control.
# Pass docker_hub_token via environment variable:
#   export TF_VAR_docker_hub_token="your-token"
# -----------------------------------------------
aws_region          = "<AWS_REGION>"
environment         = "dev"
workload_account_id = "<WORKLOAD_ACCOUNT_ID>"
docker_hub_username = "<DOCKER_HUB_USERNAME>"
EOF

# -----------------------------------------------
# environments/dev/eks/main.tf
# -----------------------------------------------
cat > environments/dev/eks/main.tf <<'EOF'
# -----------------------------------------------
# DATA SOURCES
# Reads existing dev VPC created by dev/vpc
# -----------------------------------------------
data "aws_vpc" "dev_workload" {
  provider   = aws.workload
  cidr_block = "<VPC_CIDR>"
}

data "aws_subnets" "private" {
  provider = aws.workload
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.dev_workload.id]
  }
  tags = { Type = "Private" }
}

data "aws_subnets" "public" {
  provider = aws.workload
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.dev_workload.id]
  }
  tags = { Type = "Public" }
}

data "aws_caller_identity" "current" {
  provider = aws.workload
}

# -----------------------------------------------
# ECR PULL THROUGH CACHE
# Step 0 — deploy before EKS so images are
# available when nodes first start pulling
# terraform apply -target=module.ecr_pull_through
# -----------------------------------------------
module "ecr_pull_through" {
  source = "../../../modules/ecr-pull-through"

  providers = {
    aws.workload = aws.workload
  }

  environment         = var.environment
  docker_hub_username = var.docker_hub_username
  docker_hub_token    = var.docker_hub_token
}

# -----------------------------------------------
# EKS CLUSTER MODULE
# Step 1 — deploy cluster first
# terraform apply -target=module.eks
# -----------------------------------------------
module "eks" {
  source = "../../../modules/eks"

  providers = {
    aws = aws.workload
  }

  cluster_name                         = "<CLUSTER_NAME>"
  environment                          = var.environment
  kubernetes_version                   = "1.32"
  vpc_id                               = data.aws_vpc.dev_workload.id
  private_subnet_ids                   = data.aws_subnets.private.ids
  public_subnet_ids                    = data.aws_subnets.public.ids
  cluster_endpoint_public_access_cidrs = ["0.0.0.0/0"]
  node_instance_types                  = ["t3.medium"]
  node_desired_size                    = 2
  node_min_size                        = 1
  node_max_size                        = 5
}

# -----------------------------------------------
# EKS ADDONS MODULE
# Step 2 — core addons + autoscaler + kubecost
# terraform apply -target=module.eks_addons
# -----------------------------------------------
module "eks_addons" {
  source = "../../../modules/eks-addons"

  providers = {
    aws.workload = aws.workload
    helm         = helm
    kubernetes   = kubernetes
  }

  cluster_name              = module.eks.cluster_name
  environment               = var.environment
  aws_region                = var.aws_region
  aws_account_id            = var.workload_account_id
  cluster_oidc_issuer_url   = module.eks.cluster_oidc_issuer_url
  cluster_oidc_provider_arn = module.eks.cluster_oidc_provider_arn

  depends_on = [module.eks]
}

# -----------------------------------------------
# ALB CONTROLLER MODULE
# Step 3 — deploy after core addons
# terraform apply -target=module.alb_controller
# -----------------------------------------------
module "alb_controller" {
  source = "../../../modules/alb-controller"

  providers = {
    aws.workload = aws.workload
    helm         = helm
  }

  cluster_name              = module.eks.cluster_name
  environment               = var.environment
  aws_region                = var.aws_region
  vpc_id                    = data.aws_vpc.dev_workload.id
  cluster_oidc_issuer_url   = module.eks.cluster_oidc_issuer_url
  cluster_oidc_provider_arn = module.eks.cluster_oidc_provider_arn

  depends_on = [module.eks_addons]
}

# -----------------------------------------------
# GITOPS — ARGO CD
# Step 4 — deploy after ALB controller
# Terraform installs Argo CD via Helm and creates
# the ECR OCI repo for GitOps manifests
# Argo CD reads manifests from ECR, not GitHub
# terraform apply -target=module.gitops
# -----------------------------------------------
module "gitops" {
  source = "../../../modules/gitops"

  providers = {
    aws.workload = aws.workload
    helm         = helm
    kubernetes   = kubernetes
    kubectl      = kubectl
  }

  environment    = var.environment
  aws_account_id = var.workload_account_id
  aws_region     = var.aws_region

  depends_on = [module.alb_controller]
}

# -----------------------------------------------
# GITHUB ACTIONS ROLE
# Step 5 — OIDC role for CI to push manifests
# terraform apply -target=module.github_actions_role
# -----------------------------------------------
module "github_actions_role" {
  source = "../../../modules/github-actions-role"

  providers = {
    aws = aws.workload
  }

  environment        = var.environment
  github_repo        = "<GITHUB_ORG>/<GITHUB_REPO>"
  ecr_repository_arn = module.gitops.gitops_ecr_repo_arn

  depends_on = [module.gitops]
}
EOF

# -----------------------------------------------
# modules/gitops/main.tf
# -----------------------------------------------
cat > modules/gitops/main.tf <<'EOF'
# -----------------------------------------------
# PROVIDER REQUIREMENTS
# -----------------------------------------------
terraform {
  required_providers {
    aws = {
      source                = "hashicorp/aws"
      configuration_aliases = [aws.workload]
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.0"
    }
    kubectl = {
      source  = "gavinbunney/kubectl"
      version = "~> 1.14"
    }
  }
}

# -----------------------------------------------
# ECR OCI REPOSITORY FOR GITOPS MANIFESTS
# Argo CD reads manifests from this private ECR
# repo via the ECR VPC endpoint — no internet
# egress required, fully consistent with the
# pull-through cache architecture
# -----------------------------------------------
resource "aws_ecr_repository" "gitops" {
  provider             = aws.workload
  name                 = "gitops-apps-${var.environment}"
  image_tag_mutability = "MUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = false
  }

  tags = {
    Name        = "gitops-apps-${var.environment}"
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}

# -----------------------------------------------
# ECR LIFECYCLE POLICY
# Keep last 10 OCI artifact versions
# -----------------------------------------------
resource "aws_ecr_lifecycle_policy" "gitops" {
  provider   = aws.workload
  repository = aws_ecr_repository.gitops.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep last 10 gitops artifact versions"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}

# -----------------------------------------------
# ECR REPOSITORY POLICY
# Full access for the account — covers both
# CI push (GitHub Actions) and Argo CD pull
# -----------------------------------------------
resource "aws_ecr_repository_policy" "gitops" {
  provider   = aws.workload
  repository = aws_ecr_repository.gitops.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AllowAccountAccess"
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::${var.aws_account_id}:root" }
      Action    = "ecr:*"
    }]
  })
}

# -----------------------------------------------
# ARGO CD NAMESPACE
# -----------------------------------------------
resource "kubernetes_namespace" "argocd" {
  metadata {
    name = "argocd"
    labels = {
      name        = "argocd"
      Environment = var.environment
      ManagedBy   = "Terraform"
    }
  }
}

# -----------------------------------------------
# ARGO CD HELM RELEASE
# Images routed via ECR pull-through cache
# Dex disabled — not needed for single-user dev
# Redis image overridden to docker-hub prefix
# -----------------------------------------------
resource "helm_release" "argocd" {
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  namespace        = kubernetes_namespace.argocd.metadata[0].name
  version          = "7.3.4"
  timeout          = 900
  wait             = true
  wait_for_jobs    = true
  create_namespace = false
  atomic           = false

  set { name = "redis-ha.enabled";      value = "false" }
  set { name = "controller.replicas";   value = "1" }
  set { name = "server.replicas";       value = "1" }
  set { name = "repoServer.replicas";   value = "1" }
  set { name = "applicationSet.replicas"; value = "1" }
  set { name = "server.insecure";       value = "true" }
  set { name = "dex.enabled";           value = "false" }

  set {
    name  = "redis.image.repository"
    value = "${var.aws_account_id}.dkr.ecr.${var.aws_region}.amazonaws.com/docker-hub/library/redis"
  }

  set {
    name  = "global.image.repository"
    value = "${var.aws_account_id}.dkr.ecr.${var.aws_region}.amazonaws.com/quay/argoproj/argocd"
  }

  set { name = "server.resources.requests.cpu";      value = "50m" }
  set { name = "server.resources.requests.memory";   value = "64Mi" }
  set { name = "server.resources.limits.cpu";        value = "200m" }
  set { name = "server.resources.limits.memory";     value = "128Mi" }
  set { name = "controller.resources.requests.cpu";  value = "100m" }
  set { name = "controller.resources.requests.memory"; value = "128Mi" }
  set { name = "controller.resources.limits.cpu";    value = "500m" }
  set { name = "controller.resources.limits.memory"; value = "512Mi" }

  depends_on = [kubernetes_namespace.argocd]
}

# -----------------------------------------------
# ARGO CD ECR CREDENTIALS SECRET
# Argo CD needs an ECR token to pull the OCI
# chart. Token is fetched at apply time.
# ECR tokens expire every 12 hours — rerun
# terraform apply to refresh.
# -----------------------------------------------
data "aws_ecr_authorization_token" "token" {
  provider = aws.workload
}

resource "kubernetes_secret" "argocd_ecr_creds" {
  metadata {
    name      = "ecr-credentials"
    namespace = kubernetes_namespace.argocd.metadata[0].name
    labels = {
      "argocd.argoproj.io/secret-type" = "repository"
    }
  }

  data = {
    type      = "helm"
    name      = "ecr-gitops"
    url       = "${var.aws_account_id}.dkr.ecr.${var.aws_region}.amazonaws.com"
    enableOCI = "true"
    username  = "AWS"
    password  = data.aws_ecr_authorization_token.token.password
  }

  depends_on = [helm_release.argocd]
}

# -----------------------------------------------
# ARGO CD ROOT APP
# Points at ECR OCI repo — fully private
# gavinbunney/kubectl defers CRD validation to
# apply time so this works in the same run that
# installs Argo CD via Helm above
# -----------------------------------------------
resource "kubectl_manifest" "argocd_root_app" {
  yaml_body = <<-YAML
    apiVersion: argoproj.io/v1alpha1
    kind: Application
    metadata:
      name: root-app
      namespace: argocd
      labels:
        Environment: ${var.environment}
        ManagedBy: Terraform
    spec:
      project: default
      source:
        repoURL: ${var.aws_account_id}.dkr.ecr.${var.aws_region}.amazonaws.com
        chart: gitops-apps-${var.environment}
        targetRevision: "0.0.1"
      destination:
        server: https://kubernetes.default.svc
        namespace: argocd
      syncPolicy:
        automated:
          prune: true
          selfHeal: true
        syncOptions:
          - CreateNamespace=true
  YAML

  depends_on = [helm_release.argocd]
}
EOF

# -----------------------------------------------
# modules/gitops/variables.tf
# -----------------------------------------------
cat > modules/gitops/variables.tf <<'EOF'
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
EOF

# -----------------------------------------------
# modules/gitops/outputs.tf
# -----------------------------------------------
cat > modules/gitops/outputs.tf <<'EOF'
output "argocd_namespace" {
  description = "Namespace where Argo CD is deployed"
  value       = kubernetes_namespace.argocd.metadata[0].name
}

output "argocd_access_instructions" {
  description = "How to access the Argo CD UI"
  value       = "kubectl port-forward svc/argocd-server -n argocd 8080:80 then open http://localhost:8080"
}

output "argocd_initial_password_command" {
  description = "Command to retrieve the initial Argo CD admin password"
  value       = "kubectl get secret argocd-initial-admin-secret -n argocd -o jsonpath='{.data.password}' | base64 -d"
}

output "root_app_name" {
  description = "Name of the root Argo CD Application resource"
  value       = "root-app"
}

output "gitops_ecr_repo_url" {
  description = "ECR OCI repository URL — push manifests here from CI"
  value       = aws_ecr_repository.gitops.repository_url
}

output "gitops_ecr_repo_arn" {
  description = "ARN of the ECR OCI repository — passed to github-actions-role module"
  value       = aws_ecr_repository.gitops.arn
}

output "gitops_ecr_registry" {
  description = "ECR registry hostname — used for docker login in CI"
  value       = "${var.aws_account_id}.dkr.ecr.${var.aws_region}.amazonaws.com"
}
EOF

# -----------------------------------------------
# modules/github-actions-role/main.tf
# -----------------------------------------------
cat > modules/github-actions-role/main.tf <<'EOF'
# -----------------------------------------------
# PROVIDER REQUIREMENTS
# -----------------------------------------------
terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
  }
}

# -----------------------------------------------
# GITHUB OIDC PROVIDER
# Created once per AWS account — allows GitHub
# Actions to authenticate via OIDC federation
# so no long-lived AWS keys are stored in GitHub
# -----------------------------------------------
resource "aws_iam_openid_connect_provider" "github" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1"]

  tags = {
    Name        = "github-actions-oidc"
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}

# -----------------------------------------------
# GITHUB ACTIONS IAM ROLE
# Trust is scoped to a specific repo only
# -----------------------------------------------
resource "aws_iam_role" "github_actions" {
  name = var.role_name

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = aws_iam_openid_connect_provider.github.arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringLike = {
          "token.actions.githubusercontent.com:sub" = "repo:${var.github_repo}:*"
        }
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })

  tags = {
    Name        = var.role_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}

# -----------------------------------------------
# ECR PUSH POLICY
# Scoped to the specific ECR OCI repo
# -----------------------------------------------
resource "aws_iam_role_policy" "ecr_push" {
  name = "${var.role_name}-ecr-push"
  role = aws_iam_role.github_actions.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:CompleteLayerUpload",
          "ecr:InitiateLayerUpload",
          "ecr:PutImage",
          "ecr:UploadLayerPart",
          "ecr:DescribeRepositories",
          "ecr:ListImages",
        ]
        Resource = var.ecr_repository_arn
      }
    ]
  })
}
EOF

# -----------------------------------------------
# modules/github-actions-role/variables.tf
# -----------------------------------------------
cat > modules/github-actions-role/variables.tf <<'EOF'
variable "environment" {
  description = "Environment name — used in tags"
  type        = string
}

variable "role_name" {
  description = "Name of the IAM role GitHub Actions will assume"
  type        = string
  default     = "GitHubActionsRole"
}

# -----------------------------------------------
# GITHUB REPO — format: owner/repo-name
# Replace with your own GitHub org/repo
# Trust is scoped to this repo only
# -----------------------------------------------
variable "github_repo" {
  description = "GitHub repo in owner/repo format — trust scoped to this repo only"
  type        = string
  default     = "<GITHUB_ORG>/<GITHUB_REPO>"
}

variable "ecr_repository_arn" {
  description = "ARN of the ECR repository GitHub Actions is allowed to push to"
  type        = string
}
EOF

# -----------------------------------------------
# modules/github-actions-role/outputs.tf
# -----------------------------------------------
cat > modules/github-actions-role/outputs.tf <<'EOF'
output "role_arn" {
  description = "ARN of the GitHub Actions IAM role"
  value       = aws_iam_role.github_actions.arn
}

output "role_name" {
  description = "Name of the GitHub Actions IAM role"
  value       = aws_iam_role.github_actions.name
}
EOF

# -----------------------------------------------
# modules/terraform-state-role/main.tf
# -----------------------------------------------
cat > modules/terraform-state-role/main.tf <<'EOF'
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
EOF

# -----------------------------------------------
# gitops/apps/dev/sample-app-app.yaml
# -----------------------------------------------
cat > gitops/apps/dev/sample-app-app.yaml <<'EOF'
# -----------------------------------------------
# ARGO CD APPLICATION — SAMPLE APP
# Argo CD reads this from the root-app and
# creates a child Application that syncs the
# sample-app/ folder to the cluster
# -----------------------------------------------
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: sample-app
  namespace: argocd
  labels:
    environment: dev
    managed-by: argocd
  finalizers:
    - resources-finalizer.argocd.argoproj.io
spec:
  project: default
  source:
    repoURL: <WORKLOAD_ACCOUNT_ID>.dkr.ecr.<AWS_REGION>.amazonaws.com
    chart: gitops-apps-dev
    targetRevision: "0.0.1"
  destination:
    server: https://kubernetes.default.svc
    namespace: sample-app
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
      - CreateNamespace=true
EOF

# -----------------------------------------------
# gitops/apps/dev/postgresql-app.yaml
# -----------------------------------------------
cat > gitops/apps/dev/postgresql-app.yaml <<'EOF'
# -----------------------------------------------
# ARGO CD APPLICATION — POSTGRESQL
# Raw Kubernetes manifests — no Bitnami chart
# Bitnami pulls from charts.bitnami.com which
# requires internet. This uses ECR pull-through
# cache instead (docker-hub/library/postgres)
# -----------------------------------------------
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: postgresql
  namespace: argocd
  labels:
    environment: dev
    managed-by: argocd
  finalizers:
    - resources-finalizer.argocd.argoproj.io
spec:
  project: default
  source:
    repoURL: <WORKLOAD_ACCOUNT_ID>.dkr.ecr.<AWS_REGION>.amazonaws.com
    chart: gitops-apps-dev
    targetRevision: "0.0.1"
  destination:
    server: https://kubernetes.default.svc
    namespace:
EOF
