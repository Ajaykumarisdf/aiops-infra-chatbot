variable "project_name" {
  description = "Project name"
  type        = string
}

variable "aws_region" {
  description = "AWS region"
  type        = string
}

variable "lambda_function_name" {
  description = "Lambda function name for CloudWatch metrics"
  type        = string
}

variable "rds_instance_id" {
  description = "RDS instance ID for CloudWatch metrics"
  type        = string
}

variable "api_gateway_id" {
  description = "API Gateway ID for CloudWatch metrics"
  type        = string
}

variable "ecs_cluster_name" {
  description = "ECS cluster name for CloudWatch metrics"
  type        = string
}

variable "alert_email" {
  description = "Email address for CloudWatch alarm notifications (optional)"
  type        = string
  default     = ""
}
