#!/bin/bash
# Step 3: build cassandra-nod for linux/amd64 on the M4 and push it to the registry.
# Runs on: M4.  Usage: ./build_image.sh
set -u
. "$(dirname "$0")/lib.sh"

JMX_VERSION="${JMX_VERSION:-1.0.1}"
URL="https://repo1.maven.org/maven2/io/prometheus/jmx/jmx_prometheus_javaagent/$JMX_VERSION/jmx_prometheus_javaagent-$JMX_VERSION.jar"
JAR="$JL/image/jmx_prometheus_javaagent.jar"

steg "Jag hämtar JMX Exporter $JMX_VERSION från Maven Central; det är Java-agenten som visar heap och GC för Prometheus."
curl -fsSL -o "$JAR" "$URL" || fel "Kunde inte hämta $URL"

steg "Jag jämför jar-filens SHA-1 med den som Maven Central publicerar, så filen inte är trasig."
want="$(curl -fsSL "$URL.sha1" | awk '{print $1}')"
if command -v shasum >/dev/null; then got="$(shasum -a 1 "$JAR" | awk '{print $1}')"; else got="$(sha1sum "$JAR" | awk '{print $1}')"; fi
[ "$want" = "$got" ] && ok "SHA-1 stämmer: $got" || fel "SHA-1 stämmer inte (väntat $want, fick $got)"

steg "Jag bygger imagen för linux/amd64, eftersom noderna har Intel-CPU och M4 har ARM."
podman build --platform linux/amd64 -t "$IMAGE" -t localhost/cassandra-nod:5.0 "$JL/image" || fel "Bygget misslyckades"

steg "Jag kontrollerar att imagen verkligen är amd64."
podman image inspect "$IMAGE" --format '{{.Os}}/{{.Architecture}}'

steg "Jag pushar imagen till registryt på $REGISTRY så att alla noder kan hämta den."
podman push --tls-verify=false "$IMAGE" || fel "Push misslyckades. Kör ./registry.sh först."

steg "Registryt ska nu lista cassandra-nod."
curl -fsS "http://$REGISTRY/v2/_catalog"; echo
