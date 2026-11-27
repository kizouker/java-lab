#!/bin/bash
# Step 2b: make M4 and every node trust the plain-HTTP registry on the M4.
# Writes one drop-in file 50-javalab.conf. No other config is touched.
# Runs on: M4.  Usage: ./trust_registry.sh [all|m4|<node>...]
set -u
. "$(dirname "$0")/lib.sh"

CONF="$(printf '[[registry]]\nlocation = "%s"\ninsecure = true\n' "$REGISTRY")"
B64="$(printf '%s\n' "$CONF" | base64 | tr -d '\n')"
VM_FILE=/etc/containers/registries.conf.d/50-javalab.conf

TARGETS="${*:-all}"
[ "$TARGETS" = "all" ] && TARGETS="m4 $(node_names | tr '\n' ' ')"

steg "Registryt har ingen TLS, så Podman måste få veta att $REGISTRY är okej att använda utan HTTPS."
printf '%s\n' "$CONF"

for t in $TARGETS; do
  if [ "$t" = "m4" ]; then
    steg "M4: filen läggs i Podman-VM:en, eftersom det är där bygg och push sker."
    podman machine ssh "echo $B64 | base64 -d | sudo tee $VM_FILE >/dev/null" \
      && ok "M4 litar på $REGISTRY" || varn "M4: misslyckades"
    continue
  fi
  node_get "$t"
  if [ "$N_NET" = "vm" ]; then
    steg "$N_NAME kör Podman i en VM; filen läggs i VM:en via 'podman machine ssh'."
    on_node "$N_PODMAN machine ssh \"echo $B64 | base64 -d | sudo tee $VM_FILE >/dev/null\"" \
      && ok "$N_NAME litar på $REGISTRY" || varn "$N_NAME: misslyckades"
  else
    steg "$N_NAME kör Podman rootless; filen läggs i din egen ~/.config, så sudo behövs inte."
    on_node "mkdir -p ~/.config/containers/registries.conf.d && echo $B64 | base64 -d > ~/.config/containers/registries.conf.d/50-javalab.conf" \
      && ok "$N_NAME litar på $REGISTRY" || varn "$N_NAME: misslyckades (SSH?)"
  fi
done
