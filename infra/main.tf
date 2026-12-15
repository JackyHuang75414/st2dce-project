resource "terraform_data" "cluster" {
  input            = var.cluster_name
  triggers_replace = var.cluster_name

  provisioner "local-exec" {
    command = "kind create cluster --name ${self.input} --kubeconfig kubeconfig --wait 180s"
  }

  provisioner "local-exec" {
    when    = destroy
    command = "kind delete cluster --name ${self.input} --kubeconfig kubeconfig"
  }
}

resource "terraform_data" "namespace" {
  input = {
    name    = var.namespace
    context = "kind-${terraform_data.cluster.output}"
  }

  triggers_replace = [
    terraform_data.cluster.id,
    var.namespace
  ]

  provisioner "local-exec" {
    command = "kubectl --kubeconfig kubeconfig --context ${self.input.context} create namespace ${self.input.name}"
  }

  provisioner "local-exec" {
    when    = destroy
    command = "kubectl --kubeconfig kubeconfig --context ${self.input.context} delete namespace ${self.input.name} --ignore-not-found"
  }
}
