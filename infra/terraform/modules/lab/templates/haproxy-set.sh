#!/usr/bin/env bash
# Live switch on the HAProxy VM, without recreating it.
# Usage: sudo haproxy-set <blue|green> <roundrobin|leastconn|source>
# Changes the active pool and the balance mode, then reloads HAProxy
# (reload keeps open connections). Runs haproxy-discover if it exists.
set -euo pipefail

color=${1:?usage: haproxy-set <blue|green> <roundrobin|leastconn|source>}
strategy=${2:?usage: haproxy-set <blue|green> <roundrobin|leastconn|source>}
BASE=/etc/haproxy/haproxy.cfg.base

case "$color" in blue | green) ;; *) echo "bad color: $color" >&2; exit 1 ;; esac
case "$strategy" in roundrobin | leastconn | source) ;; *) echo "bad strategy: $strategy" >&2; exit 1 ;; esac

sed -i -E \
  -e "s/^( *default_backend ).*/\1viggen_${color}/" \
  -e "s/^( *balance ).*/\1${strategy}/" \
  -e "s/^# active pool: .*/# active pool: ${color}, strategy: ${strategy}/" \
  "$BASE"

if [ -x /usr/local/bin/haproxy-discover ]; then
  /usr/local/bin/haproxy-discover
fi
# Apply the change even when the server list did not change.
sed -i -E \
  -e "s/^( *default_backend ).*/\1viggen_${color}/" \
  -e "s/^( *balance ).*/\1${strategy}/" \
  /etc/haproxy/haproxy.cfg
haproxy -c -f /etc/haproxy/haproxy.cfg >/dev/null
systemctl reload haproxy
echo "active=${color} strategy=${strategy}"
