################################################################################
# Root Outputs
################################################################################

# ─── API Gateway ─────────────────────────────────────────────────────────────

output "api_gateway_url" {
  description = "API Gateway invoke URL — use this to chat with the bot"
  value       = module.api_gateway.api_endpoint
}

output "chat_endpoint" {
  description = "POST this URL with {\"question\": \"...\"} to chat"
  value       = "${module.api_gateway.api_endpoint}/chat"
}

output "health_endpoint" {
  description = "Health check endpoint"
  value       = "${module.api_gateway.api_endpoint}/health"
}

# ─── RDS ─────────────────────────────────────────────────────────────────────

output "rds_endpoint" {
  description = "RDS PostgreSQL endpoint"
  value       = module.rds.db_endpoint
}

# ─── Monitoring ─────────────────────────────────────────────────────────────

output "grafana_url" {
  description = "Grafana dashboard URL (admin / your password)"
  value       = module.ecs.grafana_url
}

output "prometheus_url" {
  description = "Prometheus URL"
  value       = module.ecs.prometheus_url
}

output "monitoring_alb_dns" {
  description = "Monitoring ALB DNS name"
  value       = module.ecs.alb_dns_name
}

# ─── Bedrock ─────────────────────────────────────────────────────────────────

output "knowledge_base_id" {
  description = "Bedrock Knowledge Base ID"
  value       = module.bedrock.knowledge_base_id
}

output "kb_s3_bucket" {
  description = "S3 bucket for Knowledge Base documents — upload your docs here"
  value       = module.bedrock.s3_bucket_name
}

# ─── CloudWatch ─────────────────────────────────────────────────────────────

output "cloudwatch_dashboard" {
  description = "CloudWatch dashboard name — view in AWS Console"
  value       = module.monitoring.dashboard_name
}
