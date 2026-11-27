#!/bin/bash
# Step 6a: one cassandra-stress run from the M4 against one node, then GC numbers
# for exactly that time window, read from Prometheus.
# Runs on: M4.  Usage: ./stress.sh hp15 [antal skrivningar, default 1000000]
set -u
. "$(dirname "$0")/lib.sh"
node_get "${1:-hp15}"
N="${2:-1000000}"
PROM=http://127.0.0.1:9090

q() { # q '<promql>' -> first value
  curl -fsS --get "$PROM/api/v1/query" --data-urlencode "query=$1" \
    | grep -o '"value":\[[^]]*\]' | head -1 | sed 's/.*,"\(.*\)"\]/\1/'
}

steg "Jag kollar att Cassandra på $N_NAME svarar på CQL-porten $N_IP:9042."
port_open "$N_IP" 9042 || fel "$N_NAME svarar inte. Kör ./deploy.sh $N_NAME"

steg "Jag väntar tills $N_NAME ser alla noder i klustret som UN (Up, Normal); annars fallerar skrivningar med 'only 0 alive'."
RF="$(wait_ring_up "$N_NAME" 240)" || fel "$N_NAME ser inte alla noder som UN efter 4 min. Kör: ./deploy.sh status $N_NAME"
ok "Klustret har $RF noder, alla UN"
node_get "${1:-hp15}"

heap_mb="$(q "jvm_memory_max_bytes{area=\"heap\",node=\"$N_NAME\"} / 1048576")"
steg "Servern har just nu max-heap ${heap_mb%%.*} MB; det är det värde experimentet ändrar."

START=$(date +%s)
LOG="$JL/data/stress-$N_NAME-heap${heap_mb%%.*}M-$(date +%Y%m%d-%H%M).txt"
steg "cassandra-stress gör $N skrivningar mot $N_NAME med replikeringsfaktor $RF, så att VARJE nod får en kopia av varje rad och hela lasten landar på $N_NAME."
podman run --rm --name javalab-stress docker.io/library/cassandra:5.0 \
  /opt/cassandra/tools/bin/cassandra-stress write n="$N" cl=ONE \
  -schema "replication(strategy=SimpleStrategy,factor=$RF)" keyspace="javalab_rf$RF" \
  -rate threads=32 -node "$N_IP" -mode native cql3 2>&1 | tee "$LOG"
END=$(date +%s); DUR=$((END - START)); [ $DUR -lt 60 ] && DUR=60

steg "Nu frågar jag Prometheus vad GC gjorde på $N_NAME under just de $DUR sekunderna."
sel="node=\"$N_NAME\""
gc_s="$(q "sum(increase(jvm_gc_collection_seconds_sum{$sel}[${DUR}s]))")"
gc_n="$(q "sum(increase(jvm_gc_collection_seconds_count{$sel}[${DUR}s]))")"
peak="$(q "max_over_time(jvm_memory_used_bytes{area=\"heap\",$sel}[${DUR}s]) / 1048576")"
p99="$(q "max_over_time(cassandra_clientrequest_latency_99thpercentile{scope=\"Write\",$sel}[${DUR}s]) / 1000")"

{
  echo ""
  echo "=== Sammanfattning ($N_NAME, max-heap ${heap_mb%%.*} MB) ==="
  echo "Tid för körningen:          $((END - START)) s"
  echo "Antal GC under körningen:   ${gc_n%%.*}"
  echo "Total GC-tid:               $gc_s s"
  echo "Högsta heap-användning:     ${peak%%.*} MB"
  echo "Värsta p99 skrivlatens:     $p99 ms"
  grep -E '^(Op rate|Latency mean|Latency 99th|Total operation time)' "$LOG"
  echo "Grafana för detta fönster:  http://127.0.0.1:3000/d/javalab-jvm?var-node=$N_NAME&from=$((START*1000 - 60000))&to=$((END*1000 + 60000))"
} | tee -a "$LOG"
ok "Sparat i $LOG"
