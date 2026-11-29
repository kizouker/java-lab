#!/bin/bash
# Step 5, Apple `container` version: Prometheus + Grafana on the M4 without Podman (Rickard, 2026-11-29).
# The Podman version (monitoring.sh) is kept; this one reuses its prometheus.yml (`./monitoring.sh config`).
# Runs on: M4 (macOS, Apple container CLI, same as NATS in localhost_for_agents scripts/m4/nats_container.sh).
# Usage: ./monitoring_container.sh [start|stop|check]
# Differences from Podman: no pod, so Grafana reaches Prometheus by its container IP (written into a
# generated datasource in data/), and containers reach the M4 itself on the vmnet gateway (192.168.64.1, guess).
# No named volumes: metrics and Grafana state are lost when the containers are removed (fine for a lab).
set -u
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
. "$(dirname "$0")/lib.sh"
M="$JL/monitoring"
GEN="$JL/data/grafana-provisioning"
PROM=javalab-prometheus; GRAF=javalab-grafana
GATEWAY="${CONTAINER_GATEWAY:-192.168.64.1}"
export AGENT_TARGET="${AGENT_TARGET:-$GATEWAY:9466}"

command -v container >/dev/null || fel "Apple container CLI saknas (brew install container)"
state() { container ls -a 2>/dev/null | awk -v n="$1" '$1 == n {print $5}'; }
ip_of() { container inspect "$1" 2>/dev/null | grep -o '"address" *: *"[0-9.]*' | grep -o '[0-9.]*$' | head -1; }

case "${1:-start}" in
  stop)
    steg "Jag stoppar och tar bort Prometheus och Grafana (containrarna, inte konfigurationen)."
    container rm -f "$GRAF" "$PROM" 2>/dev/null; ok "borta"; exit 0 ;;
  check)
    echo "container service: $(container system status >/dev/null 2>&1 && echo running || echo 'not running')"
    echo "$PROM: $(state $PROM) $(ip_of $PROM)"
    echo "$GRAF: $(state $GRAF) $(ip_of $GRAF)"
    curl -fsS --max-time 3 'http://127.0.0.1:9090/api/v1/query?query=up' | tr '{' '\n' | grep -o '"job":"[^"]*".*"value":\[[^]]*\]' || varn "Prometheus svarar inte"
    exit 0 ;;
  start) ;;
  *) sed -n '2,9p' "$0"; exit 2 ;;
esac

steg "Containertjänsten måste köra (samma som för NATS)."
container system status >/dev/null 2>&1 || container system start || fel "container system start misslyckades"

steg "Portarna 9090 (Prometheus) och 3000 (Grafana) måste vara lediga."
PC_SCRIPT="${PORT_CHECK:-$HOME/kod/002_Agents_Team/localhost_for_agents/scripts/m4/port_check.sh}"
if [ -x "$PC_SCRIPT" ]; then "$PC_SCRIPT" 9090 3000 || fel "port upptagen, se ovan"; else varn "hittar inte port_check.sh, hoppar över"; fi

steg "prometheus.yml skrivs från nodes.conf; agent-exportern nås på $AGENT_TARGET."
"$JL/monitoring.sh" config || fel "kunde inte skriva prometheus.yml"

steg "Prometheus startar (1 CPU, 512 MB), port bara på 127.0.0.1."
container rm -f "$PROM" >/dev/null 2>&1
container run -d --name "$PROM" --memory 512M --cpus 1 -p 127.0.0.1:9090:9090 \
  -v "$M":/etc/javalab docker.io/prom/prometheus:v2.55.1 \
  --config.file=/etc/javalab/prometheus.yml --storage.tsdb.path=/prometheus >/dev/null || fel "Prometheus startar inte"
sleep 3
PROM_IP="$(ip_of $PROM)"; [ -n "$PROM_IP" ] || fel "hittar inte Prometheus IP (container inspect $PROM)"
ok "Prometheus på $PROM_IP"

steg "Grafana får en datakälla som pekar på Prometheus IP (genererad i data/, inte i git)."
mkdir -p "$GEN/datasources" "$GEN/dashboards"
sed "s#http://localhost:9090#http://$PROM_IP:9090#" "$M/grafana/provisioning/datasources/prometheus.yml" > "$GEN/datasources/prometheus.yml"
cp "$M/grafana/provisioning/dashboards/"*.yml "$GEN/dashboards/"

steg "Grafana startar (1 CPU, 512 MB), inloggning av eftersom porten bara nås från M4."
container rm -f "$GRAF" >/dev/null 2>&1
container run -d --name "$GRAF" --memory 512M --cpus 1 -p 127.0.0.1:3000:3000 \
  -e GF_AUTH_ANONYMOUS_ENABLED=true -e GF_AUTH_ANONYMOUS_ORG_ROLE=Admin -e GF_AUTH_DISABLE_LOGIN_FORM=true \
  -v "$GEN":/etc/grafana/provisioning \
  -v "$M/grafana/dashboards":/var/lib/grafana/dashboards \
  docker.io/grafana/grafana-oss:11.3.0 >/dev/null || fel "Grafana startar inte"

steg "Jag väntar och visar vilka mål Prometheus når (1 = svarar)."
sleep 8
curl -fsS 'http://127.0.0.1:9090/api/v1/query?query=up' | tr '{' '\n' | grep -o '"job":"[^"]*".*"value":\[[^]]*\]' || varn "Prometheus svarar inte ännu"

ok "Grafana: http://127.0.0.1:3000/d/javalab-jvm"
ok "Agents:  http://127.0.0.1:3000/d/agents (exportern: METRICS_BIND=$GATEWAY scripts/agents/exporter/agent_exporter.sh start)"
