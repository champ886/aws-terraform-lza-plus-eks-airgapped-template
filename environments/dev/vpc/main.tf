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
