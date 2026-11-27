#!/bin/bash
# Show RAM, the biggest processes, and every Java process with its heap flags.
# Read only. Runs on: M4.  Usage: ./memory.sh <node|all>   (node names from nodes.conf)
set -u
. "$(dirname "$0")/lib.sh"

REMOTE='
echo "--- RAM (MB)"
free -m 2>/dev/null | head -2 || echo "(free saknas, troligen macOS)"
echo "--- 7 största processer (RSS i MB)"
ps -eo rss=,user=,comm= 2>/dev/null | sort -rn | head -7 | awk "{printf \"%6d MB  %-10s %s\n\", \$1/1024, \$2, \$3}"
echo "--- Java-processer"
found=0
for pid in $(pgrep -x java 2>/dev/null); do
  found=1
  args=$(ps -o args= -p "$pid")
  rss=$(ps -o rss= -p "$pid" | awk "{print int(\$1/1024)}")
  who=$(ps -o user= -p "$pid"); age=$(ps -o etime= -p "$pid" | tr -d " ")
  xmx=$(printf "%s" "$args" | grep -oE -- "-Xmx[^ ]+" | tail -1)
  xms=$(printf "%s" "$args" | grep -oE -- "-Xms[^ ]+" | tail -1)
  gc=$(printf "%s" "$args" | grep -oE -- "-XX:\+Use[A-Za-z]+GC" | tail -1)
  main=$(printf "%s" "$args" | grep -oE -- "-jar [^ ]+" | tail -1)
  [ -n "$main" ] || main=$(printf "%s" "$args" | awk "{print \$NF}")
  echo "pid $pid  användare $who  kört $age  RSS ${rss} MB"
  echo "    heap: ${xmx:-(-Xmx ej satt = JVM väljer 1/4 av RAM)} ${xms}  gc: ${gc:-(standard, G1)}"
  echo "    vad:  $main"
  printf "    rad:  %.200s\n" "$args"
done
[ $found = 1 ] || echo "(ingen java-process)"
'

T="${1:-all}"
[ "$T" = "all" ] && T="$(node_names | tr '\n' ' ')"
for n in $T; do
  node_get "$n"
  steg "Jag läser minnet på $N_NAME ($N_ALIAS): RAM, största processer och Java-processer med heap-inställning."
  on_node 'sh -s' <<< "$REMOTE" || varn "SSH till $N_ALIAS gick inte"
done
