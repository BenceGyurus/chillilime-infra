variable "proxmox_host" {
  type = string
}

variable "proxmox_username" {
  type = string
}

variable "proxmox_password" {
  type      = string
  sensitive = true
}

variable "proxmox_insecure" {
  type    = bool
  default = false
}

variable "cluster_name" {
  type    = string
  default = "Bence's lab cluster"
}

variable "talos_version" {
  type    = string
  default = "v1.14.8"
}

variable "talos_iso_datastore" {
  type    = string
  default = "local"
}

variable "gateway" {
  type    = string
  default = "10.1.1.1"
}

variable "dns_servers" {
  type    = list(string)
  default = ["8.8.8.8", "1.1.1.1"]
}
