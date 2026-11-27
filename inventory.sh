#!/bin/bash
# Step 1: inventory of the tailnet and every work node. Changes nothing.
# Runs on: M4.  Usage: ./inventory.sh
set -u
. "$(dirname "$0")/lib.sh"

OUT="$JL/data/inventory-$(date +%Y%m%d-%H%M).txt"

steg "tailscale status visar alla datorer i ditt tailnet och om de är online just nu."
tailscale status || varn "tailscale svarade inte. Kör: tailscale up"

steg "M4 är kontrollnoden; jag läser dess Tailscale-IP och om Podman-VM:en kör."
ok "M4 Tailscale-IP: $M4_TS_IP"
if podman info >/dev/null 2>&1; then
  ok "Podman på M4: $(podman --version)"
else
  varn "Podman svarar inte på M4. Kör: podman machine start"
fi

# Runs on each node via 'sh -s'. Prints one line: key=value|key=value...
REMOTE='
os=$(uname -s 2>/dev/null); arch=$(uname -m 2>/dev/null)
ts=nej; wsl=nej; free=?; total=?
case "$os" in
  Linux)
    . /etc/os-release 2>/dev/null; name="$PRETTY_NAME"
    free=$(awk "/MemAvailable/{printf \"%d\", \$2/1024}" /proc/meminfo)
    total=$(awk "/MemTotal/{printf \"%d\", \$2/1024}" /proc/meminfo)
    grep -qi microsoft /proc/version && wsl=ja
    ip -4 addr show tailscale0 >/dev/null 2>&1 && ts=ja ;;
  Darwin)
    name="macOS $(sw_vers -productVersion)"
    total=$(( $(sysctl -n hw.memsize) / 1048576 ))
    ps=$(sysctl -n hw.pagesize)
    pages=$(vm_stat | awk "/Pages (free|inactive|speculative)/{gsub(\"\\\\.\",\"\",\$NF); s+=\$NF} END{print s}")
    free=$(( pages * ps / 1048576 )) ;;
esac
pm=""
for p in podman /opt/podman/bin/podman /usr/local/bin/podman /opt/homebrew/bin/podman; do
  command -v "$p" >/dev/null 2>&1 && { pm="$p"; break; }
done
pv=saknas; [ -n "$pm" ] && pv=$("$pm" --version 2>/dev/null | awk "{print \$3}")
echo "os=$name|arch=$arch|ram_free_mb=$free|ram_total_mb=$total|wsl=$wsl|tailscale0=$ts|podman=$pv|podman_bin=$pm"
'

printf '%-8s %-10s %-16s %-26s %-7s %-12s %-9s %s\n' NOD SSH TAILSCALE OS ARCH "RAM LEDIGT" PODMAN NÄT > "$OUT"

for n in $(node_names); do
  node_get "$n"
  steg "Jag testar SSH till $N_NAME ($N_ALIAS) och läser OS, CPU-arkitektur, RAM och Podman."
  if ! line="$(ssh $SSH_OPTS "$N_ALIAS" 'sh -s' <<< "$REMOTE" 2>&1)"; then
    varn "SSH till $N_ALIAS gick inte: $(printf '%s' "$line" | tail -1)"
    varn "Tips: är noden vaken och online i 'tailscale status'? Testa: ssh $N_ALIAS hostname"
    printf '%-8s %-10s %-16s %s\n' "$N_NAME" "NEJ" "$N_IP" "(ingen SSH)" >> "$OUT"
    continue
  fi
  line="$(printf '%s\n' "$line" | grep '^os=' | tail -1)"
  if [ -z "$line" ]; then
    varn "$N_NAME svarade, men inte med sh. Troligen Windows (PowerShell). Podman ligger då i WSL."
    printf '%-8s %-10s %-16s %s\n' "$N_NAME" "ja" "$N_IP" "(Windows-skal?)" >> "$OUT"
    continue
  fi
  get() { printf '%s' "$line" | tr '|' '\n' | awk -F= -v k="$1" '$1==k{sub(/^[^=]*=/,""); print}'; }
  os="$(get os)"; arch="$(get arch)"; free="$(get ram_free_mb)"; total="$(get ram_total_mb)"
  wsl="$(get wsl)"; ts="$(get tailscale0)"; pv="$(get podman)"; pbin="$(get podman_bin)"
  ok "OS: $os ($arch), RAM ledigt $free av $total MB, Podman: $pv ($pbin)"

  # Advice
  [ "$arch" = "x86_64" ] || varn "Arkitekturen är $arch. Imagen byggs för linux/amd64 (x86_64)."
  if [ "$pv" = "saknas" ]; then
    case "$os" in
      macOS*) varn "Podman saknas. Installera Intel-.pkg från podman.io (så som på mbp2017)." ;;
      *)      varn "Podman saknas. Installera med: ssh -t $N_ALIAS 'sudo apt install -y podman'" ;;
    esac
  fi
  [ "$free" != "?" ] && [ "$free" -lt 2500 ] 2>/dev/null && varn "Under 2,5 GB ledigt RAM. Cassandra med 1G heap blir trångt här."
  if [ "$N_NET" = "host" ] && [ "$ts" != "ja" ]; then
    varn "nodes.conf säger nät=host, men tailscale0 syns inte i Linux. Byt till 'vm' eller installera Tailscale i denna Linux."
  fi
  [ "$wsl" = "ja" ] && varn "Detta är WSL. Tailscale-IP:n i nodes.conf måste vara WSL:ens egen, inte Windows."
  [ -n "$pbin" ] && [ "$pbin" != "$N_PODMAN" ] && varn "Podman ligger i $pbin, nodes.conf säger $N_PODMAN. Rätta nodes.conf."

  printf '%-8s %-10s %-16s %-26s %-7s %-12s %-9s %s\n' "$N_NAME" ja "$N_IP" "$os" "$arch" "$free/$total" "$pv" "$N_NET" >> "$OUT"
done

steg "Här är sammanställningen; den sparas också i $OUT."
cat "$OUT"
