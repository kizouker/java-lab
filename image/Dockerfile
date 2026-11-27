# cassandra-nod: Cassandra 5 + Prometheus JMX Exporter as a Java agent.
# Build on the M4 with --platform linux/amd64 (the nodes are x86_64).
# No RUN steps, so nothing needs CPU emulation during the build.
FROM docker.io/library/cassandra:5.0

# The jar is downloaded and checksum-checked by build_image.sh.
COPY jmx_prometheus_javaagent.jar /opt/jmx/jmx_prometheus_javaagent.jar
COPY cassandra-jmx.yml            /opt/jmx/cassandra-jmx.yml

# Heap size is set per pod. cassandra-env.sh reads these two.
# With G1 (default on Java 17) HEAP_NEWSIZE is ignored, but setting both
# avoids the "set them in pairs" check.
ENV MAX_HEAP_SIZE=1G \
    HEAP_NEWSIZE=200M \
    JVM_EXTRA_OPTS="-javaagent:/opt/jmx/jmx_prometheus_javaagent.jar=9404:/opt/jmx/cassandra-jmx.yml"

# 7000 gossip, 9042 CQL, 9404 Prometheus metrics
EXPOSE 7000 9042 9404
