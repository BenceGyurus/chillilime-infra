output "talos_schematic_id" {
  value = talos_image_factory_schematic.this.id
}

output "talos_iso_url" {
  value = data.talos_image_factory_urls.this.urls.iso
}

output "talos_iso_file_id" {
  value = proxmox_download_file.talos_iso.id
}

output "talos_installer_image" {
  value = data.talos_image_factory_urls.this.urls.installer
}

output "talosconfig" {
  value     = data.talos_client_configuration.this.talos_config
  sensitive = true
}

output "kubeconfig" {
  value     = talos_cluster_kubeconfig.this.kubeconfig_raw
  sensitive = true
}
