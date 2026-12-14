locals {
  control_plane_nodes = {
    for name, node in local.nodes : name => node if node.role == "controlplane"
  }
  control_plane_ip = local.nodes["lab-talos-controlplane"].ip
}

resource "talos_machine_secrets" "this" {
  talos_version = var.talos_version
}

data "talos_machine_configuration" "this" {
  for_each = local.nodes

  cluster_name     = var.cluster_name
  cluster_endpoint = "https://${local.control_plane_ip}:6443"
  machine_type     = each.value.role
  machine_secrets  = talos_machine_secrets.this.machine_secrets
  talos_version    = var.talos_version

  config_patches = concat(
    [
      yamlencode({
        apiVersion = "v1alpha1"
        kind       = "UnattendedInstallConfig"
        installer = {
          image = data.talos_image_factory_urls.this.urls.installer
        }
        provisioning = {
          diskSelector = {
            match = "disk.dev_path == \"/dev/sda\""
          }
          wipe = false
        }
      }),
      yamlencode({
        apiVersion = "v1alpha1"
        kind       = "HostnameConfig"
        hostname   = each.key
        auto       = "off"
      }),
      yamlencode({
        apiVersion = "v1alpha1"
        kind       = "LinkAliasConfig"
        name       = "net0"
        selector = {
          match = "mac(link.hardware_addr) == \"${lower(each.value.mac)}\""
        }
      }),
      yamlencode({
        apiVersion = "v1alpha1"
        kind       = "LinkConfig"
        name       = "net0"
        up         = true
        addresses = [
          {
            address = "${each.value.ip}/24"
          },
        ]
        routes = [
          {
            gateway = var.gateway
          },
        ]
      }),
      yamlencode({
        apiVersion = "v1alpha1"
        kind       = "ResolverConfig"
        nameservers = [
          for ip in var.dns_servers : {
            address = ip
          }
        ]
        hostDNS = {
          enabled              = true
          forwardKubeDNSToHost = true
        }
      }),
    ],
    each.value.data_disk_gb > 0 ? [
      yamlencode({
        apiVersion = "v1alpha1"
        kind       = "UserVolumeConfig"
        name       = "longhorn"
        provisioning = {
          diskSelector = {
            match = "!system_disk"
          }
          minSize = "${max(1, each.value.data_disk_gb - 1)}GiB"
          grow    = true
        }
        filesystem = {
          type = "xfs"
        }
      }),
    ] : []
  )
}

resource "talos_machine_configuration_apply" "this" {
  for_each = local.nodes

  depends_on = [proxmox_virtual_environment_vm.talos]

  client_configuration        = talos_machine_secrets.this.client_configuration
  machine_configuration_input = data.talos_machine_configuration.this[each.key].machine_configuration
  node                        = each.value.ip
  endpoint                    = each.value.ip
}

resource "talos_machine_bootstrap" "this" {
  depends_on = [talos_machine_configuration_apply.this]

  client_configuration = talos_machine_secrets.this.client_configuration
  node                 = local.control_plane_ip
  endpoint             = local.control_plane_ip
}

data "talos_client_configuration" "this" {
  cluster_name         = var.cluster_name
  client_configuration = talos_machine_secrets.this.client_configuration
  endpoints            = [for node in values(local.control_plane_nodes) : node.ip]
  nodes                = [for node in values(local.nodes) : node.ip]
}

resource "talos_cluster_kubeconfig" "this" {
  depends_on = [talos_machine_bootstrap.this]

  client_configuration = talos_machine_secrets.this.client_configuration
  node                 = local.control_plane_ip
  endpoint             = local.control_plane_ip
}
