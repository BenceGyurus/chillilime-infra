# Talos Kubernetes-klaszter Proxmoxon

A Terraform teljes egészében előkészíti és elindítja a Talos klasztert: letölti az egyedi
Talos ISO-t Proxmoxra, létrehozza a három VM-et, rátolja a konfigurációkat, elindítja az
etcd-t (bootstrap), és kimenetként visszaadja a `talosconfig` és `kubeconfig` fájlokat.
Nincs Debian template, SSH, Docker-telepítő vagy külön konfiguráló script.

| Proxmox név | VM ID | MAC | Erőforrások | Fix IP |
| --- | --- | --- | --- | --- |
| lab-talos-controlplane | 401 | `02:54:41:4C:00:20` | 2 vCPU, 4 GiB RAM, 32 GiB OS | `10.1.1.20` |
| lab-talos-worker-1 | 410 | `02:54:41:4C:00:21` | 4 vCPU, 6 GiB RAM, 32 GiB OS + 20 GiB Longhorn (`scsi1`) | `10.1.1.21` |
| lab-talos-worker-2 | 411 | `02:54:41:4C:00:22` | 4 vCPU, 6 GiB RAM, 32 GiB OS + 20 GiB Longhorn (`scsi1`) | `10.1.1.22` |

- **Control plane (master):** itt fut a Kubernetes API és az ütemező. Az etcd tárolja
  a klaszter állapotát. Egyetlen control plane esetén nincs tartalék: ha kiesik,
  a futó Podok tovább működhetnek, de nincs új ütemezés. Készíts külön etcd-mentést.
- **Worker:** az alkalmazások Podjait futtatja. Mindhárom VM ugyanazon a fizikai gépen van.
- **`main.tf`:** a control plane 2 vCPU és 4 GiB RAM, a két worker 4-4 vCPU és 6-6 GiB RAM,
  mindegyik 32 GiB rendszerlemezzel (`scsi0`), plusz a két worker egy-egy 20 GiB-os
  Longhorn adatlemezzel (`scsi1`) — összesen 10 vCPU, 16 GiB RAM, 136 GiB lemez
  (3×32 GiB OS + 2×20 GiB Longhorn). A `scsi0` az első boot eszköz, így telepítés után
  a gép a lemezről indul, üres lemeznél pedig az `ide2` ISO-ról. Az `initialization`
  blokk (`ide3` nocloud cloud-init drive) rögtön az első booton beállítja a fix IPv4-et
  (`/24`, `10.1.1.1` gateway) és a DNS szervereket (`8.8.8.8`, `1.1.1.1`),
  így nincs szükség DHCP-foglalásra.
- **`image.tf`:** a `siderolabs/talos` providerrel az Image Factoryból automatikusan
  elkészíti az egyedi schematicot (`siderolabs/iscsi-tools`, `siderolabs/util-linux-tools`,
  `siderolabs/qemu-guest-agent`), és letölti a hozzá tartozó `nocloud-amd64.iso` fájlt a
  Proxmox `local` tárolójába. Külön kézi ISO-feltöltés nem kell.
- **`cluster.tf` és `outputs.tf`:** legenerálja a klaszter titkait és a gépenkénti
  konfigurációt (`UnattendedInstallConfig` a `/dev/sda` lemezre és az egyedi installer
  image-re, `HostnameConfig`, `LinkAliasConfig` + `LinkConfig` a fix IP-hez,
  `ResolverConfig` a DNS szerverekhez, valamint a workereken `UserVolumeConfig`
  `name: longhorn` beállítással a `/var/mnt/longhorn` csatoláshoz), alkalmazza a három
  node-ra, elvégzi a bootstrapet, majd érzékeny outputként kiadja a `talosconfig` és
  `kubeconfig` fájlokat. A klaszter titkai a local (Gitből kizárt) `terraform.tfstate`
  fájlba kerülnek.
- **`variables.tf` és `.env.template`:** a Proxmox elérését, a klaszter nevét (`chillilime`),
  a Talos verziót (`v1.14.8`), az ISO tárolót (`local`), az átjárót (`10.1.1.1`) és a
  DNS szervereket (`["8.8.8.8", "1.1.1.1"]`) adják meg.

## 1. Előkészítés

Ellenőrizd a `chililime` node-ot, a `vm-disk1` tárolót, a `vmbr1` bridge-et,
valamint hogy a táblázatban lévő azonosítók és IP-címek (`10.1.1.20`–`.22`) szabadok,
és kívül esnek az OPNsense dinamikus DHCP poolján (külön OPNsense DHCP-foglalás nem
szükséges a `nocloud` cloud-init miatt). A gépek érjék el egymást és az internetet,
a kezelőgépről pedig legyen elérhető a Talos API (TCP 50000) és a Kubernetes API (TCP 6443).

A saját gépeden kell Terraform, valamint az ellenőrzéshez és későbbi használathoz
`talosctl` (`v1.14.x`) és `kubectl`.

## 2. Klaszter létrehozása és telepítése

```bash
cd terraform/talos
cp -n .env.template .env
```

Töltsd ki a `.env` fájlt a Proxmox URL-lel (pl. `https://10.1.1.2:8006/`),
felhasználóval és jelszóval. A `TF_VAR_talos_iso` megadására nincs szükség,
mert az ISO-t az `image.tf` kezeli.
A TLS-ellenőrzés aktív; saját CA esetén bízz meg benne a kezelőgépen.
A `TF_VAR_proxmox_insecure=true` kikapcsolja a tanúsítvány ellenőrzését.
Az összes további parancsot ebből a könyvtárból futtasd.

```bash
set -a
source .env
set +a
terraform init
terraform validate
terraform plan
```

Ha a terv rendben van, futtasd a `terraform apply` parancsot. Ez létrehozza a VM-eket,
feltelepíti a Talost a `/dev/sda` lemezre, és elvégzi a klaszter bootstrapjét.

## 3. `talosconfig` és `kubeconfig` kinyerése és ellenőrzés

A kész konfigurációs fájlokat közvetlenül a Terraform outputból tudod kimenteni a Gitből
kizárt `generated/` könyvtárba:

```bash
mkdir -p generated
terraform output -raw talosconfig > generated/talosconfig
terraform output -raw kubeconfig > generated/kubeconfig
chmod 600 generated/talosconfig generated/kubeconfig
export TALOSCONFIG="$PWD/generated/talosconfig"
export KUBECONFIG="$PWD/generated/kubeconfig"
talosctl health -n 10.1.1.20
kubectl get nodes -o wide
```

A `talosconfig` a Talos API (pl. `talosctl`), a `kubeconfig` a Kubernetes API (`kubectl`)
adminisztrátori hozzáférése. Mindkettő érzékeny adat; a `generated/` mappa és a
`terraform.tfstate` is kizárt a Gitből.

A két workerre már elő van készítve a 20 GiB-os `scsi1` adatlemez és a `UserVolumeConfig`
(`name: longhorn` → `/var/mnt/longhorn`), amelyet Talos v1.14 automatikusan átad a
kubeletnek. Longhorn telepítéskor állítsd be a `defaultSettings.defaultDataPath=/var/mnt/longhorn`
értéket és a `persistence.defaultClassReplicaCount=2` (vagy egy hoston `1`) opciót.

A sikeres telepítésnél mindhárom gép `Ready`. A `terraform destroy` a VM-ekkel
együtt a rendszerlemezeket és az egyetlen etcd-példányt is törli.
