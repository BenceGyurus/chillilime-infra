terraform {
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = ">=0.60.0"
    }
  }
}

provider "proxmox" {
  endpoint = var.proxmox_host
  username = var.proxmox_username
  password = var.proxmox_password
  insecure = true
}

locals {
  vms = {
    zabbix-1 = { vm_id = 210, ip = "10.1.1.9/24" }
    zabbix-2 = { vm_id = 211, ip = "10.1.1.10/24" }
    zabbix-db = { vm_id = 220, ip = "10.1.1.11/24" }
    loadbalancer = { vm_id = 230, ip = "10.1.1.12/24" }
  }
}

resource "proxmox_virtual_environment_vm" "zabbix" {
  for_each = local.vms

  node_name   = "chililime"
  name        = each.key
  started     = true
  on_boot     = true
  description = "Zabbix Debian VM (${each.key})"
  tags        = ["debian", "zabbix", "terraform"]

  vm_id = each.value.vm_id

  agent {
    enabled = true
  }

  cpu {
    cores = 2
  }

  memory {
    dedicated = 4096
  }

  clone {
    vm_id        = 100
    node_name    = "chililime"
    datastore_id = "vm-disk1"
    full         = true
  }

  disk {
    datastore_id = "vm-disk1"
    interface    = "scsi0"
    size         = 20
  }

  network_device {
    bridge = "vmbr1"
    model  = "virtio"
  }

  initialization {
    datastore_id = "vm-disk1"

    user_account {
      username = var.vm_username
      password = var.vm_password
      keys     = [trimspace(file(pathexpand("~/.ssh/id_ed25519.pub")))]
    }

    ip_config {
      ipv4 {
        address = each.value.ip
        gateway = "10.1.1.1"
      }
    }

    dns {
      servers = ["8.8.8.8", "1.1.1.1"]
    }
  }
}

output "vms" {
  value = {
    for k, v in local.vms : k => {
      vm_id = v.vm_id
      ip    = split("/", v.ip)[0]
    }
  }
}
