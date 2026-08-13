output "alb_dns_name" {
  description = "Public URL of the load balancer - open this in your browser"
  value       = module.compute.alb_dns_name
}

output "db_endpoint" {
  description = "RDS connection endpoint (only reachable from inside the VPC)"
  value       = module.database.db_endpoint
}
