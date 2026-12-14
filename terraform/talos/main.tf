terraform {
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "0.115.0"
    }
  }
}

provider "proxmox" {
  endpoint = var.proxmox_host
  username = var.proxmox_username
  password = var.proxmox_password
  insecure = var.proxmox_insecure
}

locals {
  nodes = {
    talos-cp-01     = { vm_id = 120, mac = "02:54:41:4C:00:20", role = "controlplane" }
    talos-worker-01 = { vm_id = 121, mac = "02:54:41:4C:00:21", role = "worker" }
    talos-worker-02 = { vm_id = 122, mac = "02:54:41:4C:00:22", role = "worker" }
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
    cores = 2
    type  = "host"
  }

  memory {
    dedicated = 4096
  }

  disk {
    datastore_id = "vm-disk1"
    interface    = "scsi0"
    size         = 32
  }

  cdrom {
    file_id   = var.talos_iso
    interface = "ide2"
  }

  network_device {
    bridge      = "vmbr1"
    model       = "virtio"
    mac_address = each.value.mac
  }
}
