# java-lab – lär dig JVM-minne och GC med Cassandra

*A home lab for learning JVM heap and garbage collection: Cassandra 5 nodes over Tailscale, Prometheus JMX Exporter, Grafana, and cassandra-stress. Podman only. Docs in Swedish.*

Allt körs från en kontrollnod (här en MacBook M4) i Terminal. Ett steg i taget.

Vill du se GC:n i slow motion först? Se [java-heap-simulator](https://github.com/kizouker/java-heap-simulator).

## Du behöver

- En kontrollnod med Podman och Tailscale (macOS eller Linux).
- 1–4 arbetsnoder (x86_64) med SSH-nyckel, Podman och Tailscale.
- Ungefär 2,5 GB ledigt RAM per nod för 1G heap.

## Bilden

```
                 Tailscale (100.x.x.x)
  ┌──────────── M4 (kontrollnod) ─────────────┐
  │ registry :5000   Prometheus :9090         │
  │ Grafana :3000    cassandra-stress         │
  └──────┬──────────────┬──────────────┬──────┘
         │ pull image   │ scrape :9404 │ CQL :9042
   ┌─────┴────┐   ┌─────┴────┐   ┌─────┴────┐   ┌──────────┐
   │ hp15     │   │ asus     │   │ mbp2017  │   │ mx13     │
   │ seed     │   │ seed     │   │          │   │          │
   │ Cassandra│◄─►│ Cassandra│◄─►│ Cassandra│◄─►│ Cassandra│  gossip :7000
   │ +JMX-agent   │ +JMX-agent   │ +JMX-agent   │ +JMX-agent
   └──────────┘   └──────────┘   └──────────┘   └──────────┘
```

Varje Cassandra är en JVM. JMX Exporter är en Java-agent inne i samma JVM.
Den visar heap och GC som text på port 9404. Prometheus läser den. Grafana ritar.

## Filer

| Fil | Steg | Vad |
|---|---|---|
| `nodes.conf.example` | – | Mall för dina noder: namn, SSH-alias, Tailscale-IP, nätläge, seed |
| `inventory.sh` | 1 | Tailscale, OS, CPU, RAM, SSH, Podman per nod |
| `memory.sh` | 1 | RAM, största processer, Java-processer med `-Xmx` |
| `registry.sh` | 2 | `registry:2` på M4, port 5000 |
| `trust_registry.sh` | 2 | Noderna litar på registryt (utan HTTPS) |
| `image/` | 3 | Dockerfile + JMX-regler |
| `build_image.sh` | 3 | Bygger amd64 och pushar |
| `render.sh` | 4 | Skriver `kube/<nod>.yaml` |
| `deploy.sh` | 4 | `podman kube play` via SSH |
| `monitoring.sh` | 5 | Prometheus + Grafana på M4 |
| `stress.sh`, `experiment.sh` | 6 | Lasttest och jämförelse |

## Steg 0 – en gång

```bash
git clone https://github.com/kizouker/java-lab ~/javalab
```

- Hämtar labbet till mappen `~/javalab`.

```bash
cd ~/javalab && cp nodes.conf.example nodes.conf
```

- Skapar din egen `nodes.conf` från mallen.
- Öppna den och fyll i dina noders namn, SSH-alias och Tailscale-IP (`tailscale status` visar dem).
- `nodes.conf` hålls utanför git, så dina IP-adresser hamnar inte på GitHub.

## Steg 1 – inventering

```bash
./inventory.sh PC
```

- Kör `tailscale status`, sedan SSH till varje nod i `nodes.conf`.
- Visar OS, CPU-arkitektur, ledigt RAM och Podman-version.
- Ger tips om något saknas. Ändrar ingenting.

Om Podman saknas på en Linux-nod:

```bash
ssh -t asus-ts 'sudo apt install -y podman'
```

- `-t` ger ett riktigt terminalfönster så `sudo` kan fråga efter lösenord.
- Byt `asus-ts` mot nodens SSH-alias.

## Steg 2 – registry

```bash
./registry.sh PC
```

- Startar `registry:2` på M4, bundet till M4:s Tailscale-IP, port 5000.
- Om bindningen inte går används `tailscale serve` (samma lösning som NATS).

```bash
./trust_registry.sh PC
```

- Lägger filen `50-javalab.conf` med `insecure = true` på M4 och alla noder.
- Linux: i `~/.config/containers/registries.conf.d/`, utan sudo.
- macOS (mbp2017, M4): i Podman-VM:en.

## Steg 3 – image

```bash
./build_image.sh PC
```

- Hämtar JMX Exporter från Maven Central och kontrollerar SHA-1.
- `podman build --platform linux/amd64` – noderna har Intel-CPU, M4 har ARM.
- Pushar `<M4-IP>:5000/cassandra-nod:5.0`.
- `MAX_HEAP_SIZE` sätts per podd i YAML-filen.

## Steg 4 – utrullning (bara hp15 först)

```bash
./deploy.sh hp15 PC
```

- Skriver `kube/hp15.yaml`, hämtar imagen, kör `podman kube play`.
- Väntar tills port 9042 svarar. Visar `nodetool status`.

Resten bara efter ditt ja. Skriptet frågar också själv:

```bash
./deploy.sh asus PC
```

```bash
./deploy.sh status PC
```

- `UN` = Up, Normal. Noden är med i klustret.

## Steg 5 – övervakning

```bash
./monitoring.sh PC
```

- En podd med Prometheus och Grafana, bara på `127.0.0.1` på M4.

```bash
open http://127.0.0.1:3000/d/javalab-jvm
```

- Dashboarden: en kolumn per nod. Rader: heap, GC-tid, medelpaus, GC per minut, p99.

## Steg 6 – experimentet

```bash
./experiment.sh hp15 PC
```

- Körning 1: hp15 med 1G heap, 1 miljon skrivningar från M4.
- Paus 2 minuter.
- Körning 2: samma last, 512M heap.
- Efter varje körning: sammanfattning och en Grafana-länk till just det tidsfönstret.

## Vad du ska titta efter i Grafana

| Panel | 1G heap | 512M heap | Varför |
|---|---|---|---|
| Heap | Stora sågtänder | Små, täta sågtänder | Mindre plats → young gen fylls fortare |
| GC per minut | Färre | Fler | Varje GC städar en mindre yta |
| Medelpaus | Ungefär lika eller något längre | Kortare var för sig | G1 siktar på korta pauser |
| GC-tid per sekund | Lägre | Högre | Fler GC totalt äter CPU |
| Old Gen | Växer långsamt | Når taket, mixed GC oftare | Memtables lever länge och hamnar i Old Gen |
| p99 skriv | Jämnare | Fler toppar | Varje paus stoppar alla trådar en kort stund |

Om 512M blir för lite kan du se `OutOfMemoryError` eller att podden startar om.
Det är också ett resultat. Kolla loggen:

```bash
ssh hp15-ts podman logs --tail 50 cassandra-hp15-cassandra PC
```

## Städa

```bash
./deploy.sh down hp15
```

```bash
./monitoring.sh stop
```

## Lärdomar från första körningen

- **macOS + Podman:** en port bunden direkt på Tailscale-IP:n nåddes inte från andra noder. `registry.sh` kör därför registryt på `127.0.0.1` och öppnar porten med `tailscale serve`.
- **Port already in use: 7199:** en annan Cassandra kördes redan på noden. Med `hostNetwork` krockar podden med allt som lyssnar på värden. Kolla med `sudo ss -ltnp`.
- **`only 0 alive` från cassandra-stress:** med RF=1 på flera noder äger målnoden bara en del av nycklarna. `stress.sh` väntar nu tills alla noder är `UN` och skriver med RF = antal noder.
- **tailscaled startade inte efter omstart:** `sudo systemctl enable --now tailscaled`.

## Kända risker

- `nodes.conf` har nätläge `host` för Linux (podden ser `tailscale0` direkt) och `vm` för macOS.
- Data ligger i Podman-volymen `cassandra-data` och sparas vid omstart.
