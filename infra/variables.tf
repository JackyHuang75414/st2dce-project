variable "cluster_name" {
  type    = string
  default = "st2dce-preview"

  validation {
    condition     = can(regex("^st2dce-[a-z0-9-]*[a-z0-9]$", var.cluster_name))
    error_message = "Use a dedicated st2dce- cluster name."
  }
}

variable "namespace" {
  type    = string
  default = "dev"

  validation {
    condition     = contains(["dev", "staging"], var.namespace)
    error_message = "Choose dev or staging."
  }
}
