#!/bin/bash
# Shared helpers for the javalab scripts. Sourced, not run.
# Works with macOS bash 3.2 (no associative arrays).

JL="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mkdir -p "$JL/data"

# Your nodes. Copy the example once: cp nodes.conf.example nodes.conf
if [ ! -f "$JL/nodes.conf" ]; then
  printf 'nodes.conf saknas. Kör: cp nodes.conf.example nodes.conf och fyll i dina noder.\n' >&2
  exit 1
fi

# Control node Tailscale IP. Override with: M4_TS_IP=1.2.3.4 ./script.sh
if [ -z "${M4_TS_IP:-}" ]; then
  M4_TS_IP="$(tailscale ip -4 2>/dev/null | head -1)"
  [ -n "$M4_TS_IP" ] || { printf 'Hittar ingen Tailscale-IP. Kör tailscale up, eller sätt M4_TS_IP=...\n' >&2; exit 1; }
fi
REGISTRY="$M4_TS_IP:5000"
IMAGE="$REGISTRY/cassandra-nod:5.0"
JMX_PORT=9404

SSH_OPTS="-o BatchMode=yes -o ConnectTimeout=8"

# One sentence in Swedish before every step.
steg() { printf '\n\033[1;36m▶ %s\033[0m\n' "$*"; }
ok()   { printf '  \033[32m✔ %s\033[0m\n' "$*"; }
varn() { printf '  \033[33m! %s\033[0m\n' "$*"; }
fel()  { printf '  \033[31m✖ %s\033[0m\n' "$*" >&2; exit 1; }

# All node lines without comments.
node_lines() { grep -v '^[[:space:]]*#' "$JL/nodes.conf" | awk 'NF'; }
node_names() { node_lines | awk '{print $1}'; }

# node_get NAME -> sets N_NAME N_ALIAS N_IP N_NET N_PODMAN N_SEED
node_get() {
  local line
  line="$(node_lines | awk -v n="$1" '$1==n')"
  [ -n "$line" ] || fel "Noden '$1' finns inte i nodes.conf"
  read -r N_NAME N_ALIAS N_IP N_NET N_PODMAN N_SEED <<< "$line"
}

# Comma list of seed IPs.
seeds() { node_lines | awk '$6=="ja"{print $3}' | paste -sd, -; }

on_node() { ssh $SSH_OPTS "$N_ALIAS" "$@"; }

# Small portable TCP check (macOS and Linux).
port_open() { nc -z -w 3 "$1" "$2" >/dev/null 2>&1; }

# nodetool status from node $1 (sets N_* via node_get).
ring_status() { node_get "$1"; on_node "$N_PODMAN exec cassandra-$N_NAME-cassandra nodetool status" 2>/dev/null; }

# Wait until node $1 sees every ring member as UN (Up/Normal). Prints the ring size.
# Returns 1 after $2 seconds (default 240).
wait_ring_up() {
  local n="$1" max="${2:-240}" waited=0 out total up
  while :; do
    out="$(ring_status "$n")"
    total="$(printf '%s\n' "$out" | grep -cE '^[UD][NLJM] ')"
    up="$(printf '%s\n' "$out" | grep -cE '^UN ')"
    if [ "$total" -gt 0 ] && [ "$up" = "$total" ]; then echo "$total"; return 0; fi
    [ "$waited" -ge "$max" ] && { printf '%s\n' "$out" >&2; return 1; }
    sleep 5; waited=$((waited + 5))
  done
}
