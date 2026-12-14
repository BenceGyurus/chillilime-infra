terraform {
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "0.115.0"
    }
    talos = {
      source  = "siderolabs/talos"
      version = "0.12.0"
    }
  }
}

provider "proxmox" {
  endpoint = var.proxmox_host
  username = var.proxmox_username
  password = var.proxmox_password
  insecure = var.proxmox_insecure
}

provider "talos" {}

locals {
  nodes = {
    lab-talos-controlplane = { vm_id = 401, mac = "02:54:41:4C:00:20", ip = "10.1.1.200", role = "controlplane", cpu = 2, memory = 4096, data_disk_gb = 0 }
    lab-talos-worker-1     = { vm_id = 410, mac = "02:54:41:4C:00:21", ip = "10.1.1.210", role = "worker", cpu = 4, memory = 6144, data_disk_gb = 20 }
    lab-talos-worker-2     = { vm_id = 411, mac = "02:54:41:4C:00:22", ip = "10.1.1.211", role = "worker", cpu = 4, memory = 6144, data_disk_gb = 20 }
  }
}

resource "proxmox_virtual_environment_vm" "talos" {
  for_each = local.nodes

  node_name     = "chililime"
  name          = each.key
  vm_id         = each.value.vm_id
  tags          = [each.value.role, "talos", "terraform"]
  started       = true
  on_boot       = true
  boot_order    = ["scsi0", "ide2"]
  scsi_hardware = "virtio-scsi-single"

  cpu {
    cores = each.value.cpu
    type  = "host"
  }

  memory {
    dedicated = each.value.memory
  }

  disk {
    datastore_id = "vm-disk1"
    interface    = "scsi0"
    size         = 32
  }

  dynamic "disk" {
    for_each = each.value.data_disk_gb > 0 ? [each.value.data_disk_gb] : []

    content {
      datastore_id = "storage-mirror"
      interface    = "scsi1"
      size         = disk.value
    }
  }

  cdrom {
    file_id   = proxmox_download_file.talos_iso.id
    interface = "ide2"
  }

  network_device {
    bridge      = "vmbr1"
    model       = "virtio"
    mac_address = each.value.mac
  }

  initialization {
    datastore_id = "vm-disk1"
    interface    = "ide3"
    type         = "nocloud"

    ip_config {
      ipv4 {
        address = "${each.value.ip}/24"
        gateway = var.gateway
      }
    }

    dns {
      servers = var.dns_servers
    }
  }
}
