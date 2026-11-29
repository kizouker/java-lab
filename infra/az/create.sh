#!/usr/bin/env bash
# Perf lab with plain az commands (T17, PL-REQ-004): network + NSGs + one Viggen VM.
# Same names and CIDRs as infra/terraform/azure and infra/bicep/main.bicep.
# Every step prints one line that says what it does.
#
# Needs: az CLI, signed in (az login), the right subscription chosen.
# Settings come from the environment, never from a file in git:
#   RG                   resource group        (default rg-perflab)
#   LOCATION             Azure region          (default swedencentral)
#   VIGGEN_JAR_URL       HTTPS URL of viggen.jar (required)
#   SSH_PUBLIC_KEY_FILE  your PUBLIC key file  (default ~/.ssh/id_ed25519.pub)
#   VIGGEN_VM_SIZE       VM size               (default Standard_B1s)
# This creates resources that cost money. Remove them with: infra/destroy.sh --az
set -euo pipefail

RG=${RG:-rg-perflab}
LOCATION=${LOCATION:-swedencentral}
VIGGEN_JAR_URL=${VIGGEN_JAR_URL:?set VIGGEN_JAR_URL to the https URL of viggen.jar}
SSH_PUBLIC_KEY_FILE=${SSH_PUBLIC_KEY_FILE:-$HOME/.ssh/id_ed25519.pub}
VIGGEN_VM_SIZE=${VIGGEN_VM_SIZE:-Standard_B1s}

HERE=$(cd "$(dirname "$0")" && pwd)
CLOUD_INIT_SRC="$HERE/../bicep/viggen-cloud-init.yaml"
TAGS="project=perflab"

step() { printf '\n==> %s\n' "$*"; }

[ -r "$SSH_PUBLIC_KEY_FILE" ] || { echo "cannot read $SSH_PUBLIC_KEY_FILE" >&2; exit 1; }
case "$SSH_PUBLIC_KEY_FILE" in *.pub) ;; *) echo "SSH_PUBLIC_KEY_FILE must be a .pub file" >&2; exit 1 ;; esac

step "Show the subscription az will use (check it before you go on)"
az account show --query "{name:name, state:state}" -o table

printf '\nThis creates resource group %s in %s. It costs money.\n' "$RG" "$LOCATION"
read -r -p "Type yes to go on: " answer
[ "$answer" = "yes" ] || { echo "Stopped. Nothing created."; exit 1; }

step "Create the resource group that holds everything"
az group create -n "$RG" -l "$LOCATION" --tags "$TAGS" -o none

step "Create NSG nsg-lb: only port 80 from the internet"
az network nsg create -g "$RG" -n nsg-lb --tags "$TAGS" -o none
az network nsg rule create -g "$RG" --nsg-name nsg-lb -n allow-http-in --priority 100 \
  --direction Inbound --access Allow --protocol Tcp --source-address-prefixes Internet \
  --destination-address-prefixes 10.20.0.0/24 --destination-port-ranges 80 -o none
az network nsg rule create -g "$RG" --nsg-name nsg-lb -n deny-all-in --priority 4096 \
  --direction Inbound --access Deny --protocol '*' --source-address-prefixes '*' \
  --destination-address-prefixes '*' --destination-port-ranges '*' -o none

step "Create NSG nsg-front: web ports 80 and 3000 only from snet-lb"
az network nsg create -g "$RG" -n nsg-front --tags "$TAGS" -o none
az network nsg rule create -g "$RG" --nsg-name nsg-front -n allow-web-from-lb --priority 100 \
  --direction Inbound --access Allow --protocol Tcp --source-address-prefixes 10.20.0.0/24 \
  --destination-address-prefixes 10.20.1.0/24 --destination-port-ranges 80 3000 -o none
az network nsg rule create -g "$RG" --nsg-name nsg-front -n deny-all-in --priority 4096 \
  --direction Inbound --access Deny --protocol '*' --source-address-prefixes '*' \
  --destination-address-prefixes '*' --destination-port-ranges '*' -o none

step "Create NSG nsg-app: Viggen port 8080 and SSH only from snet-lb"
az network nsg create -g "$RG" -n nsg-app --tags "$TAGS" -o none
az network nsg rule create -g "$RG" --nsg-name nsg-app -n allow-viggen-from-lb --priority 100 \
  --direction Inbound --access Allow --protocol Tcp --source-address-prefixes 10.20.0.0/24 \
  --destination-address-prefixes 10.20.2.0/24 --destination-port-ranges 8080 -o none
az network nsg rule create -g "$RG" --nsg-name nsg-app -n allow-ssh-from-lb --priority 110 \
  --direction Inbound --access Allow --protocol Tcp --source-address-prefixes 10.20.0.0/24 \
  --destination-address-prefixes 10.20.2.0/24 --destination-port-ranges 22 -o none
az network nsg rule create -g "$RG" --nsg-name nsg-app -n deny-all-in --priority 4096 \
  --direction Inbound --access Deny --protocol '*' --source-address-prefixes '*' \
  --destination-address-prefixes '*' --destination-port-ranges '*' -o none

step "Create NSG nsg-data: SQL 1433 and RabbitMQ 5672 only from snet-app"
az network nsg create -g "$RG" -n nsg-data --tags "$TAGS" -o none
az network nsg rule create -g "$RG" --nsg-name nsg-data -n allow-sql-amqp-from-app --priority 100 \
  --direction Inbound --access Allow --protocol Tcp --source-address-prefixes 10.20.2.0/24 \
  --destination-address-prefixes 10.20.3.0/24 --destination-port-ranges 1433 5672 -o none
az network nsg rule create -g "$RG" --nsg-name nsg-data -n deny-all-in --priority 4096 \
  --direction Inbound --access Deny --protocol '*' --source-address-prefixes '*' \
  --destination-address-prefixes '*' --destination-port-ranges '*' -o none

step "Create VNet vnet-perflab 10.20.0.0/16 with the first subnet snet-lb"
az network vnet create -g "$RG" -n vnet-perflab --address-prefixes 10.20.0.0/16 \
  --subnet-name snet-lb --subnet-prefixes 10.20.0.0/24 --tags "$TAGS" -o none
az network vnet subnet update -g "$RG" --vnet-name vnet-perflab -n snet-lb \
  --network-security-group nsg-lb --default-outbound-access true -o none

step "Create subnet snet-front 10.20.1.0/24 with nsg-front"
az network vnet subnet create -g "$RG" --vnet-name vnet-perflab -n snet-front \
  --address-prefixes 10.20.1.0/24 --network-security-group nsg-front \
  --default-outbound-access true -o none

step "Create subnet snet-app 10.20.2.0/24 with nsg-app"
az network vnet subnet create -g "$RG" --vnet-name vnet-perflab -n snet-app \
  --address-prefixes 10.20.2.0/24 --network-security-group nsg-app \
  --default-outbound-access true -o none

step "Create subnet snet-data 10.20.3.0/24 with nsg-data (NSG also covers private endpoints)"
az network vnet subnet create -g "$RG" --vnet-name vnet-perflab -n snet-data \
  --address-prefixes 10.20.3.0/24 --network-security-group nsg-data \
  --private-endpoint-network-policies Enabled --default-outbound-access true -o none

step "Write cloud-init with the jar URL to a temp file (deleted at the end)"
cloud_init=$(mktemp)
trap 'rm -f "$cloud_init"' EXIT
sed "s#__JAR_URL__#${VIGGEN_JAR_URL}#" "$CLOUD_INIT_SRC" > "$cloud_init"

step "Create NIC nic-viggen-1 in snet-app (no public IP)"
az network nic create -g "$RG" -n nic-viggen-1 --vnet-name vnet-perflab --subnet snet-app \
  --tags "$TAGS" -o none

step "Create VM vm-viggen-1 (Ubuntu 24.04, Java 21, viggen.jar from cloud-init)"
az vm create -g "$RG" -n vm-viggen-1 --computer-name viggen-blue-1 \
  --image Canonical:ubuntu-24_04-lts:server:latest --size "$VIGGEN_VM_SIZE" \
  --nics nic-viggen-1 --admin-username azureuser --ssh-key-values "$SSH_PUBLIC_KEY_FILE" \
  --custom-data "$cloud_init" --storage-sku Standard_LRS --tags "$TAGS" color=blue -o none

step "Show the private IP of Viggen"
az vm list-ip-addresses -g "$RG" -n vm-viggen-1 \
  --query "[0].virtualMachine.network.privateIpAddresses[0]" -o tsv

step "Done. Remove everything with: infra/destroy.sh --az"
