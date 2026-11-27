#!/bin/bash
# Step 4: roll out the Cassandra pod to nodes with 'podman kube play' over SSH.
# Runs on: M4.
# Usage:
#   ./deploy.sh hp15                 deploy hp15 with 1G heap
#   ./deploy.sh hp15 --heap 512M     redeploy hp15 with 512M heap (data volume is kept)
#   ./deploy.sh asus mx13            more nodes: asks "ja" for each one first
#   ./deploy.sh status               nodetool status from the first node that answers
#   ./deploy.sh down hp15            stop and remove the pod (volume is kept)
set -u
. "$(dirname "$0")/lib.sh"

HEAP=1G; MODE=up; TARGETS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --heap) HEAP="$2"; shift ;;
    status) MODE=status ;;
    down)   MODE=down ;;
    all)    TARGETS="$(node_names | tr '\n' ' ')" ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    *)      TARGETS="$TARGETS $1" ;;
  esac
  shift
done

nodetool_status() {
  node_get "$1"
  on_node "$N_PODMAN exec cassandra-$N_NAME-cassandra nodetool status"
}

if [ "$MODE" = "status" ]; then
  steg "nodetool status visar vilka noder som är med i klustret: UN betyder Up och Normal."
  for n in ${TARGETS:-$(node_names)}; do nodetool_status "$n" 2>/dev/null && exit 0; done
  fel "Ingen nod svarade på nodetool"
fi

[ -n "$TARGETS" ] || fel "Ange en nod, till exempel: ./deploy.sh hp15"

# Safety rule from the ticket: hp15 first, ask before every other node.
confirm() {
  [ "$1" = "hp15" ] && return 0
  printf '\n  Rulla ut till \033[1m%s\033[0m nu? Skriv ja: ' "$1"
  read -r svar
  [ "$svar" = "ja" ]
}

deploy_one() {
  node_get "$1"
  local yaml

  if [ "$MODE" = "down" ]; then
    steg "Jag stoppar podden på $N_NAME; datavolymen cassandra-data sparas."
    render_yaml="$("$JL/render.sh" "$N_NAME" "$HEAP")"
    on_node "$N_PODMAN kube down -" < "$render_yaml"
    return
  fi

  steg "Jag skriver receptet kube/$N_NAME.yaml med heap $HEAP och seeds $(seeds)."
  yaml="$("$JL/render.sh" "$N_NAME" "$HEAP")"
  ok "$yaml"

  steg "Jag kollar att SSH och Podman svarar på $N_NAME ($N_ALIAS)."
  on_node "$N_PODMAN --version" || fel "Ingen SSH eller Podman på $N_NAME. Kör ./inventory.sh"

  if [ "$N_NET" = "host" ]; then
    steg "Linger gör att din rootless-podd får leva kvar när SSH-sessionen stängs."
    on_node 'loginctl enable-linger "$USER"' 2>/dev/null && ok "linger på" || varn "linger gick inte; podden kan stoppas vid utloggning"
  fi

  steg "$N_NAME hämtar imagen från registryt på M4; det testar samtidigt steg 2."
  on_node "$N_PODMAN pull --tls-verify=false $IMAGE" || fel "Pull misslyckades. Kör ./registry.sh och ./trust_registry.sh $N_NAME"

  steg "podman kube play startar podden från receptet; --replace byter ut en gammal podd med samma namn."
  on_node "$N_PODMAN kube play --replace --tls-verify=false -" < "$yaml" || fel "kube play misslyckades"

  steg "Cassandra tar 1–2 minuter att starta; jag väntar tills CQL-porten 9042 svarar på $N_IP."
  local i=0
  until port_open "$N_IP" 9042; do
    i=$((i + 5)); [ $i -gt 300 ] && fel "Port 9042 svarar inte efter 5 min. Se loggen: ssh $N_ALIAS $N_PODMAN logs --tail 50 cassandra-$N_NAME-cassandra"
    printf '.'; sleep 5
  done
  echo; ok "CQL svarar efter cirka $i s"

  steg "JMX Exportern ska nu visa heap-mätvärden på http://$N_IP:$JMX_PORT/metrics."
  curl -fsS "http://$N_IP:$JMX_PORT/metrics" | grep -E '^jvm_memory_(used|max)_bytes\{area="heap"' \
    || varn "Inga heap-mätvärden ännu"

  steg "nodetool status visar klustret sett från $N_NAME."
  nodetool_status "$N_NAME" || varn "nodetool svarade inte än"
}

for n in $TARGETS; do
  if confirm "$n"; then deploy_one "$n"; else varn "Hoppar över $n"; fi
done
