terraform {
  required_providers {
    oci = {
      source = "oracle/oci"
    }
  }
}

provider "oci" {
  config_file_profile = "DEFAULT"
}

variable "tenancy_ocid" {
  type = string
}

data "oci_identity_availability_domains" "ad" {
  compartment_id = var.tenancy_ocid
}

output "availability_domains" {
  value = data.oci_identity_availability_domains.ad.availability_domains[*].name
}
