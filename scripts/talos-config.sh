#!/usr/bin/env bash
set -euo pipefail
umask 077

cd "$(dirname "$0")/../terraform/talos"
control_plane=${1:?Add meg a control plane lefoglalt IP-címét!}
command -v talosctl >/dev/null || { echo 'A talosctl nem található.' >&2; exit 1; }
mkdir generated
export TALOSCONFIG="$PWD/generated/talosconfig"

talosctl gen config chillilime "https://${control_plane}:6443" \
  --install-disk /dev/sda --output generated
talosctl config endpoint "$control_plane"
talosctl config node "$control_plane"

for node in talos-cp-01 talos-worker-01 talos-worker-02; do
  role=worker
  if [[ $node == talos-cp-01 ]]; then
    role=controlplane
  fi
  talosctl machineconfig patch "generated/$role.yaml" --output "generated/$node.yaml" \
    --patch "apiVersion: v1alpha1
kind: HostnameConfig
hostname: $node
auto: off"
  talosctl validate --config "generated/$node.yaml" --mode metal
done
