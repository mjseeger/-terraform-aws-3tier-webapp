terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

module "network" {
  source       = "./modules/network"
  project_name = var.project_name
}

module "compute" {
  source            = "./modules/compute"
  project_name      = var.project_name
  vpc_id            = module.network.vpc_id
  public_subnet_ids = module.network.public_subnet_ids
  app_subnet_ids    = module.network.app_subnet_ids
  instance_type     = var.instance_type
}

module "database" {
  source                 = "./modules/database"
  project_name           = var.project_name
  vpc_id                 = module.network.vpc_id
  db_subnet_ids          = module.network.db_subnet_ids
  app_security_group_id  = module.compute.app_security_group_id
  db_instance_class      = var.db_instance_class
  db_username            = var.db_username
  db_password            = var.db_password
}
