# Talos Kubernetes-klaszter Proxmoxon

A Terraform három üres VM-et hoz létre és elindítja őket a Talos ISO-ról.
A Talos telepítését és a klaszter első indítását a saját gépedről, `talosctl`-lel
végzed. Nincs Debian template, SSH, Docker-telepítő vagy külön alkalmazástelepítés.

| Proxmox név | VM ID | MAC | Javasolt DHCP-foglalás |
| --- | --- | --- | --- |
| talos-cp-01 | 120 | `02:54:41:4C:00:20` | `10.1.1.20` |
| talos-worker-01 | 121 | `02:54:41:4C:00:21` | `10.1.1.21` |
| talos-worker-02 | 122 | `02:54:41:4C:00:22` | `10.1.1.22` |

- **Control plane (master):** itt fut a Kubernetes API és az ütemező. Az etcd tárolja
  a klaszter állapotát. Egyetlen control plane esetén nincs tartalék: ha kiesik,
  a futó Podok tovább működhetnek, de nincs új ütemezés. Készíts külön etcd-mentést.
- **Worker:** az alkalmazások Podjait futtatja. Mindhárom VM ugyanazon a fizikai gépen van.
- **`main.tf`:** VM-enként 2 vCPU, 4 GiB RAM és 32 GiB rendszerlemez, összesen
  6 vCPU, 12 GiB RAM, 96 GiB lemez. A `scsi0` az első boot eszköz, így telepítés
  után a gép a lemezről indul, üres lemeznél pedig az `ide2` ISO-ról.
- **`variables.tf` és `.env.template`:** a Proxmox elérését és az ISO helyét adják meg.
  A Talos kulcsai nem kerülnek a Terraform-state-be.

## 1. Előkészítés

Ellenőrizd a `chililime` node-ot, a `vm-disk1` tárolót, a `vmbr1` bridge-et,
valamint hogy a táblázatban lévő azonosítók és címek szabadok. **Még a VM-ek indítása
előtt** állítsd be a MAC–IP foglalásokat az OPNsense DHCP-szerverén. Ezt a modul nem végzi el.
A DHCP adjon átjárót és működő DNS-t is. A gépek érjék el egymást és az internetet.
A kezelőgépről a Talos API (TCP 50000) és a Kubernetes API (TCP 6443) legyen elérhető.

A kipróbált konfigurációgenerátorhoz használd a [Talos v1.14.8 kiadás](https://github.com/siderolabs/talos/releases/tag/v1.14.8)
`metal-amd64.iso` fájlját és az azonos verziójú `talosctl` klienst. Töltsd fel az ISO-t
a Proxmox `local` tárolójába az ISO Images alatt. A saját gépeden kell még Bash,
Terraform és az utolsó ellenőrzéshez `kubectl`.

## 2. VM-ek létrehozása

```bash
cd terraform/talos
cp -n .env.template .env
```

Töltsd ki a `.env` fájlt a Proxmox URL-lel (pl. `https://10.1.1.2:8006/`),
felhasználóval és jelszóval. Eltérő ISO-név esetén módosítsd a `TF_VAR_talos_iso` értékét.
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

Első alkalommal három új VM-et kell látnod. Ha a terv rendben van, futtasd a
`terraform apply` parancsot. Várd meg a Talos maintenance módot mindhárom konzolon.

## 3. Talos telepítése

Ellenőrizd a konzolokon az IP-ket, majd a lemezeket. Eltérő foglalásoknál írd át a címeket.

```bash
CP=10.1.1.20
WORKER1=10.1.1.21
WORKER2=10.1.1.22
for node in "$CP" "$WORKER1" "$WORKER2"; do
  talosctl get disks --insecure --nodes "$node"
done
```

**Csak akkor folytasd, ha mindhárom gépen a `/dev/sda` az új, üres rendszerlemez.**
A telepítés adatvesztést okozhat. Az `--insecure` nem ellenőrzi a gép azonosságát;
csak az első beállításhoz, megbízható belső hálózaton használd.

```bash
bash ../../scripts/talos-config.sh "$CP"
export TALOSCONFIG="$PWD/generated/talosconfig"
```

A script egyszer generál közös kulcsokat és két szerepkörmintát (`controlplane.yaml`,
`worker.yaml`), majd ezekből három névre szóló YAML-t készít és ellenőrzi őket.
A `talosconfig` a Talos API klienshitelesítése. A `generated/` titkos, Gitből kizárt
könyvtár, mentsd titkosítva. Meglévő könyvtárnál a script leáll, nehogy lecserélje
a klaszter kulcsait. Új terminálban a változókat állítsd be újra, ne generálj új kulcsokat.

```bash
talosctl apply-config --insecure -n "$CP" -f generated/talos-cp-01.yaml
talosctl apply-config --insecure -n "$WORKER1" -f generated/talos-worker-01.yaml
talosctl apply-config --insecure -n "$WORKER2" -f generated/talos-worker-02.yaml
```

## 4. A klaszter első indítása

Várd meg a telepítést és az újraindulást. Ha a `talosctl version -n "$CP"` már a
szerver verzióját is kiírja, **csak egyszer, kizárólag a control plane-en** inicializáld
az etcd-t. A workerek maguktól csatlakoznak. Normál újraindításkor nem kell bootstrap.

```bash
talosctl bootstrap -n "$CP"
talosctl health -n "$CP" --control-plane-nodes "$CP" --worker-nodes "$WORKER1,$WORKER2"
talosctl kubeconfig -n "$CP" --merge=false generated/kubeconfig
kubectl --kubeconfig generated/kubeconfig get nodes -o wide
```

A `kubeconfig` a Kubernetes API adminisztrátori hozzáférése, nem a Talosé.
A sikeres telepítésnél mindhárom gép `Ready`. A `terraform destroy` a VM-ekkel
együtt a rendszerlemezeket és az egyetlen etcd-példányt is törli.
