terraform {
 required_version = ">= 1.12.0"

 required_providers {
 kubernetes = {
 source = "hashicorp/kubernetes"
 version = "~> 3.2"
 }
 }
}

# No provider "kubernetes" {} block here by design — cluster authentication
# (host, cluster_ca_certificate, token/exec) is a caller/root-module concern,
# never configured inside a reusable module, per this suite's Authentication model convention.
