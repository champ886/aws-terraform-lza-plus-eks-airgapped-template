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
