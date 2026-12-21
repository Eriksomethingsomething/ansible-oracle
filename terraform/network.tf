resource "oci_core_vcn" "test" {
  compartment_id = var.tenancy_ocid
  cidr_blocks    = ["10.10.0.0/16"]
  display_name   = "test-vcn"
  dns_label      = "testvcn"
}

resource "oci_core_internet_gateway" "test" {
  compartment_id = var.tenancy_ocid
  vcn_id         = oci_core_vcn.test.id
  display_name   = "test-igw"
  enabled        = true
}

resource "oci_core_route_table" "test" {
  compartment_id = var.tenancy_ocid
  vcn_id         = oci_core_vcn.test.id
  display_name   = "test-rute"

  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_internet_gateway.test.id
  }
}

resource "oci_core_security_list" "test" {
  compartment_id = var.tenancy_ocid
  vcn_id         = oci_core_vcn.test.id
  display_name   = "test-brannmur"

  egress_security_rules {
    destination = "0.0.0.0/0"
    protocol    = "all"
  }

  ingress_security_rules {
    source   = "0.0.0.0/0"
    protocol = "6"
    tcp_options {
      min = 22
      max = 22
    }
  }
}

resource "oci_core_subnet" "test" {
  compartment_id    = var.tenancy_ocid
  vcn_id            = oci_core_vcn.test.id
  cidr_block        = "10.10.1.0/24"
  display_name      = "test-subnet"
  dns_label         = "testsubnet"
  route_table_id    = oci_core_route_table.test.id
  security_list_ids = [oci_core_security_list.test.id]
}
