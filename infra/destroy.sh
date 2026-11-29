#!/usr/bin/env bash
# Remove the perf lab (T07, PL-REQ-002). Shows the resource group first and
# only goes on when you type its exact name.
#
#   infra/destroy.sh           terraform destroy in infra/terraform/azure
#   infra/destroy.sh --az      az group delete (for the Bicep / az versions)
#
# Resource group: $RG, default rg-perflab.
# Terraform reads terraform.tfvars in infra/terraform/azure. It asks for
# sql_admin_password unless TF_VAR_sql_admin_password is set in your shell.
set -euo pipefail

RG=${RG:-rg-perflab}
MODE=terraform
case "${1:-}" in
  "") ;;
  --az) MODE=az ;;
  -h | --help) sed -n '2,10p' "$0"; exit 0 ;;
  *) echo "unknown option: $1 (use --az or nothing)" >&2; exit 1 ;;
esac

HERE=$(cd "$(dirname "$0")" && pwd)
TF_DIR="$HERE/terraform/azure"

echo "==> Resource group that will be destroyed:"
if ! az group show -n "$RG" -o table; then
  echo "Resource group $RG not found. Nothing to destroy." >&2
  exit 1
fi

echo "==> Resources in it:"
az resource list -g "$RG" --query "[].{name:name, type:type}" -o table

echo
read -r -p "Type the resource group name to destroy: " answer
if [ "$answer" != "$RG" ]; then
  echo "Name did not match. Nothing destroyed."
  exit 1
fi

if [ "$MODE" = terraform ]; then
  echo "==> terraform destroy in $TF_DIR"
  terraform -chdir="$TF_DIR" destroy -var "resource_group_name=$RG"
else
  echo "==> az group delete -n $RG (waits until it is gone)"
  az group delete -n "$RG" --yes
fi

echo "==> Check: is $RG still listed?"
if az group list --query "[?name=='$RG'].name" -o tsv | grep -qx "$RG"; then
  echo "Still there. Look in the portal or run this script again."
  exit 1
fi
echo "Gone. $RG is no longer in az group list."
