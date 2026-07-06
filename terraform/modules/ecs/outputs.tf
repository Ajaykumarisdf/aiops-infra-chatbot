output "cluster_id" {
  description = "ECS cluster ID"
  value       = aws_ecs_cluster.main.id
}

output "cluster_name" {
  description = "ECS cluster name"
  value       = aws_ecs_cluster.main.name
}

output "alb_dns_name" {
  description = "Monitoring ALB DNS name"
  value       = aws_lb.monitoring.dns_name
}

output "grafana_url" {
  description = "Grafana dashboard URL"
  value       = "http://${aws_lb.monitoring.dns_name}"
}

output "prometheus_url" {
  description = "Prometheus URL (via ALB)"
  value       = "http://${aws_lb.monitoring.dns_name}/prometheus"
}

output "prometheus_internal_url" {
  description = "Prometheus internal URL for Lambda"
  value       = "http://${aws_lb.monitoring.dns_name}:9090"
}
