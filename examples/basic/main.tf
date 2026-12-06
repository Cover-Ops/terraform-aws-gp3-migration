# A weekly report of gp2 volumes in Mumbai and Hyderabad and what gp3 would save. Report only.
locals {
  project     = "acme"
  environment = "production"
  owner       = "platform@acme.example"
}

provider "aws" {
  region = "ap-south-1"

  default_tags {
    tags = {
      Project     = local.project
      Environment = local.environment
      Owner       = local.owner
      CostCentre  = "engineering"
      ManagedBy   = "terraform"
    }
  }
}

module "gp3_migration" {
  source = "../.."
  # After publishing: source = "github.com/Cover-Ops/terraform-aws-gp3-migration?ref=v0.1.0"

  project        = local.project
  environment    = local.environment
  owner          = local.owner
  report_emails  = [local.owner]
  regions        = ["ap-south-1", "ap-south-2"]
  modify_volumes = false
}
