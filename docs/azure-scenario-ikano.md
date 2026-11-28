# Azure scenario: the Ikano environment (2012–2014), rebuilt

Sketched with Rickard on 2026-11-28. Nothing is built yet. Not in priority order.

## Why
Learn performance in the cloud with the Azure credit: SEK 1,977.52 left, expires 2026-12-06. Every lab gets its own resource group, so it is easy to stop. Costs below are guesses until checked on the Azure pricing page.

## The original (as Rickard remembers it; not checked)
```
              users
                |
        [ load balancer ]
     /      |       |      \
 [front1][front2][front3][front4]      4 frontend
     \      |       |      /
 [viggen1][viggen2][viggen3][viggen4]  4 middleware "Viggen" (.NET)
            |              |
      [BizTalk 1]    [BizTalk 2]
                |
            [ MS SQL ]   (?)
```
- Blue-green: first by changing hosts files (a name points at blue or green), later by switching the load balancer backend.
- Blue/green split: guess 2 blue + 2 green Viggen. Not confirmed.
- Database changes at Ikano: tool not known (SSDT is a guess).

## The rebuild (2026)
| Then | Now |
|---|---|
| Viggen (.NET) | Viggen in Spring Boot (practice for the Inter IKEA interview, JVM/GC under load) |
| Frontend | small React app |
| BizTalk | RabbitMQ (2 nodes) |
| MS SQL | Azure SQL, smallest tier |
| Hosts-file blue-green | lab 1: hosts file; lab 2: load balancer backend pool |
| Database changes | Flyway (expand / contract) |

Domain: a portfolio service for Rickard's own stock holdings.
```
 load test (fake users)
       |
   [ LB ] ---- blue-green
       |
 [frontend React]
       |
 [Viggen Spring Boot]  holdings, value, return
     |          \
 [RabbitMQ]      [Azure SQL]
     |  price events, order events
 [IB adapter] ---> Interactive Brokers (paper trading, read only)
```
- The load test never reaches Interactive Brokers (API rate limits). Load runs against our own data with simulated prices.
- Paper trading account only. No keys in files or git.
- Open: does Rickard already have an IB paper trading account?

## Node group: 2, 4 or 8 Viggen
Scale by hand first (cleaner measurements), autoscale later.
```
 req/s
   |          .....   <- flattens: bottleneck moves to SQL or RabbitMQ
   |      .
   |  .
   |________________ servers
     2   4   8
```

## Scenarios to test
1. Blue-green with hosts file, then with the load balancer. Compare.
2. Scale Viggen 2 → 4 → 8, measure req/s and p95 at each step.
3. Make the database the bottleneck on purpose, then fix it: HikariCP pool size, Redis cache, read scale-out, index, scale up.
4. Under load: a Flyway schema change (expand) and an Azure SQL tier change. Count failed calls with and without retry.
5. Expand / contract across a blue-green switch: V(n) add column, switch LB, V(n+1) drop old column.

## Other Azure use cases (from the skill's cloud track)
- Autoscale under load, cold start and JVM warm-up.
- Container memory limit: `-XX:MaxRAMPercentage`, G1 vs ZGC, OOMKilled vs OutOfMemoryError.
- Platform vs virtual threads under the same load test.
- Application Insights Java agent + Actuator.

## Rough plan (guess, costs not checked)
| Day | Lab | Cost (guess) |
|---|---|---|
| 1–2 | Load balancer + 2 instances + load test | under SEK 100 |
| 3 | Platform vs virtual threads | under SEK 50 |
| 4 | Memory limit, G1 vs ZGC | under SEK 50 |
| 5 | Autoscale | under SEK 100 |
| 6 | Application Insights | under SEK 50 |

## Next
See Flyway run locally on the M4 first (small Spring Boot app + database in a container), then in Azure.
