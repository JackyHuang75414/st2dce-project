output "cluster_name" {
  value = terraform_data.cluster.output
}

output "namespace" {
  value = terraform_data.namespace.output.name
}

output "kubernetes_context" {
  value = terraform_data.namespace.output.context
}
