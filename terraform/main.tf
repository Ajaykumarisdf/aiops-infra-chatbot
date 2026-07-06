################################################################################
# Root Module – AIOps Infrastructure Chatbot
# Orchestrates all child modules for a complete greenfield deployment
################################################################################

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "Terraform"
    }
  }
}

# ─── 1. Networking ───────────────────────────────────────────────────────────

module "networking" {
  source = "./modules/networking"

  project_name = var.project_name
}

# ─── 2. RDS PostgreSQL ──────────────────────────────────────────────────────

module "rds" {
  source = "./modules/rds"

  project_name          = var.project_name
  environment           = var.environment
  private_subnet_ids    = module.networking.private_subnet_ids
  rds_security_group_id = module.networking.rds_security_group_id
  db_instance_class     = var.db_instance_class
  db_name               = var.db_name
  db_username           = var.db_username
  db_password           = var.db_password
}

# ─── 3. Bedrock Knowledge Base ──────────────────────────────────────────────

module "bedrock" {
  source = "./modules/bedrock"

  project_name = var.project_name
}

# ─── 4. ECS (Prometheus + Grafana) ──────────────────────────────────────────

module "ecs" {
  source = "./modules/ecs"

  project_name           = var.project_name
  vpc_id                 = module.networking.vpc_id
  public_subnet_ids      = module.networking.public_subnet_ids
  ecs_security_group_id  = module.networking.ecs_security_group_id
  alb_security_group_id  = module.networking.alb_security_group_id
  grafana_admin_password = var.grafana_admin_password
}

# ─── 5. API Gateway ─────────────────────────────────────────────────────────

module "api_gateway" {
  source = "./modules/api_gateway"

  project_name      = var.project_name
  lambda_invoke_arn = module.lambda.invoke_arn
}

# ─── 6. Lambda ──────────────────────────────────────────────────────────────

module "lambda" {
  source = "./modules/lambda"

  project_name              = var.project_name
  environment               = var.environment
  private_subnet_ids        = module.networking.private_subnet_ids
  lambda_security_group_id  = module.networking.lambda_security_group_id
  bedrock_model_id          = var.bedrock_model_id
  prometheus_url            = "http://${module.ecs.alb_dns_name}:9090"
  db_host                   = module.rds.db_address
  db_port                   = module.rds.db_port
  db_name                   = module.rds.db_name
  db_username               = var.db_username
  db_password               = var.db_password
  knowledge_base_id         = module.bedrock.knowledge_base_id
  api_gateway_execution_arn = module.api_gateway.execution_arn
}

# ─── 7. Monitoring ──────────────────────────────────────────────────────────

module "monitoring" {
  source = "./modules/monitoring"

  project_name         = var.project_name
  aws_region           = var.aws_region
  lambda_function_name = module.lambda.function_name
  rds_instance_id      = module.rds.db_instance_id
  api_gateway_id       = module.api_gateway.api_id
  ecs_cluster_name     = module.ecs.cluster_name
  alert_email          = var.alert_email
}
