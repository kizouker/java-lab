#!/bin/bash
# Step 6b: the experiment. Same load twice against hp15: first 1G heap, then 512M.
# Runs on: M4.  Usage: ./experiment.sh [node, default hp15]
# stress.sh waits until the node sees the whole ring as UN, and writes with RF = ring size,
# so every write lands on the node (with RF=1 only ~1/4 did, and a restarted node failed with 'only 0 alive').
set -u
. "$(dirname "$0")/lib.sh"
NODE="${1:-hp15}"

steg "Körning 1: jag sätter $NODE till 1G heap (startar om podden) och kör 1 miljon skrivningar."
"$JL/deploy.sh" "$NODE" --heap 1G || exit 1
"$JL/stress.sh" "$NODE" 1000000 || exit 1

steg "Paus 2 minuter, så att de två körningarna syns som två separata berg i Grafana."
sleep 120

steg "Körning 2: samma last, men $NODE får bara 512M heap."
"$JL/deploy.sh" "$NODE" --heap 512M || exit 1
"$JL/stress.sh" "$NODE" 1000000 || exit 1

steg "Klart. Jämför de två sammanfattningarna ovan och öppna Grafana för hela tiden."
ok "http://127.0.0.1:3000/d/javalab-jvm?var-node=$NODE&from=now-1h&to=now"
