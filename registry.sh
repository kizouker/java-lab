#!/bin/bash
# Step 2a: start registry:2 in Podman on the M4, port 5000 on the Tailscale IP.
# Runs on: M4.  Usage: ./registry.sh
set -u
. "$(dirname "$0")/lib.sh"
NAME=javalab-registry

steg "Podman på Mac kör i en Linux-VM, så jag ser först att VM:en är igång."
podman info >/dev/null 2>&1 || podman machine start || fel "podman machine startar inte"
ok "Podman svarar"

steg "Registryt körs på 127.0.0.1 och tailscale serve öppnar port 5000 mot tailnetet (samma lösning som NATS, eftersom macOS stoppar direkt bindning)."
if podman container exists "$NAME" && podman port "$NAME" | grep -q '127.0.0.1:5000'; then
  podman start "$NAME" >/dev/null
  ok "$NAME fanns redan på 127.0.0.1:5000"
else
  podman rm -f "$NAME" >/dev/null 2>&1
  podman run -d --name "$NAME" --restart=always \
    -p 127.0.0.1:5000:5000 \
    -v javalab-registry:/var/lib/registry \
    docker.io/library/registry:2 >/dev/null || fel "registryt startar inte"
  ok "Registryt kör på 127.0.0.1:5000 (images i volymen javalab-registry finns kvar)"
fi

steg "tailscale serve vidarebefordrar $M4_TS_IP:5000 till 127.0.0.1:5000."
tailscale serve --bg --tcp 5000 tcp://127.0.0.1:5000 || fel "tailscale serve misslyckades"

steg "Jag frågar registryt vilka images det har; en tom lista betyder att det fungerar."
sleep 2
curl -fsS "http://$REGISTRY/v2/_catalog" && echo || fel "Inget svar från http://$REGISTRY/v2/_catalog"
