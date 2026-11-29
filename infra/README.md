# infra: the perf lab on Azure

The Ikano-style lab as code: one network, Viggen (Spring Boot) on 2/4/8 servers in two pools blue and green, HAProxy in front, Azure SQL behind.
Specs: perf-lab `spec.md` / `tickets.md` / `design.md` (private repo). Requirements PL-REQ-001..004, 011, 012, 020, 040.

Nothing here has been applied yet. All checks so far were offline.

## What is where

| Path | What | Ticket |
|---|---|---|
| `terraform/modules/lab/` | Cloud-neutral part: subnet plan, pool sizes, Viggen cloud-init, `haproxy.cfg`, `haproxy-set` | T18 |
| `terraform/azure/` | The real lab on Azure (uses the module) | T02, T03, T04, T06, T15 |
| `terraform/gcp/`, `terraform/aws/` | Stubs with the same inputs; README says what each part maps to | T18 |
| `bicep/main.bicep` | Network + NSGs + one Viggen VM, for learning | T17 |
| `az/create.sh` | The same with plain `az` commands, one line per step | T17 |
| `destroy.sh` | Shows the group, asks for its name, then destroys | T07 |

## The network

```
 VNet vnet-perflab 10.20.0.0/16
  snet-lb    10.20.0.0/24  vm-haproxy + pip-haproxy     in: 80 from Internet
  snet-front 10.20.1.0/24  (React later)                in: 80/3000 from snet-lb
  snet-app   10.20.2.0/24  vmss-viggen-blue / -green    in: 8080 (+22) from snet-lb
  snet-data  10.20.3.0/24  pe-sql-perflab (Azure SQL)   in: 1433/5672 from snet-app
```

Every subnet has its own NSG (`nsg-lb`, `nsg-front`, `nsg-app`, `nsg-data`) that ends with `deny-all-in`.
Azure SQL has public access off; it is only reachable through the private endpoint.

## The three shared inputs

Same in `azure/`, `gcp/` and `aws/`:

| Input | Values | Default |
|---|---|---|
| `viggen_count` | 2, 4, 8 (servers in the active pool) | 2 |
| `active_color` | blue, green | blue |
| `lb_strategy` | roundrobin, leastconn, source | roundrobin |

`standby_count` (default 0) is the size of the other pool. Set it to `viggen_count` before a blue-green switch.

How HAProxy finds Viggen: a timer on the HAProxy VM asks the Azure API every 30 s for the private IPs of both scale sets (managed identity, Reader on the group, no key on the VM).
Live switch without recreating the VM: SSH to the HAProxy VM and run `sudo haproxy-set green leastconn`.
In Terraform, `active_color` and `lb_strategy` only set the values at first boot of the HAProxy VM.

## Run it (on the M4)

Needs `terraform` (1.6 or newer) and `az`. Start in this folder:

```
cd infra/terraform/azure
```

Copy the example settings. Then open `terraform.tfvars` and fill in `viggen_jar_url` and `ssh_public_key` (git ignores this file):

```
cp terraform.tfvars.example terraform.tfvars
```

Sign in to Azure (opens the browser):

```
az login
```

Type the SQL admin password without it showing, and without it landing in a file:

```
read -rs TF_VAR_sql_admin_password && export TF_VAR_sql_admin_password
```

Download the provider (first time only):

```
terraform init
```

See what would be created. Nothing is created yet:

```
terraform plan
```

Create it. Terraform shows the plan again and waits for `yes`:

```
terraform apply
```

Scale to 4 (only the instance count changes, PL-REQ-011):

```
terraform apply -var viggen_count=4
```

Destroy everything (run from the repo root):

```
infra/destroy.sh
```

Bicep version, into its own empty group, so it does not clash with the Terraform one:

```
az group create -n rg-perflab-bicep -l swedencentral
```

```
az deployment group create -g rg-perflab-bicep -f infra/bicep/main.bicep -p sshPublicKey="$(cat ~/.ssh/id_ed25519.pub)" viggenJarUrl="$VIGGEN_JAR_URL"
```

```
RG=rg-perflab-bicep infra/destroy.sh --az
```

Plain `az` version (needs `VIGGEN_JAR_URL` set in your shell; asks for `yes` first):

```
RG=rg-perflab-az infra/az/create.sh
```

```
RG=rg-perflab-az infra/destroy.sh --az
```

## Cost per hour (guess, check Azure pricing)

All numbers are guesses from list prices I remember, not checked on the Azure pricing page. USD to SEK guessed at 11.

| Part | Size | Guess per hour |
|---|---|---|
| HAProxy VM | Standard_B1s | about USD 0.012 |
| Viggen VM, each | Standard_B1s | about USD 0.012 |
| OS disks, each | Standard HDD | about USD 0.002 |
| Public IP | Standard, static | about USD 0.005 |
| Private endpoint | – | about USD 0.01 |
| Azure SQL serverless | GP_S_Gen5_1, 0.5–1 vCore | about USD 0.26–0.52 while online, almost 0 while paused |

Rough total, guess: 2 Viggen about SEK 3.5–6.5 per hour, 8 Viggen about SEK 4.5–7.5 per hour.
SQL is the biggest part. It pauses after `sql_auto_pause_minutes` (default 60) without use.
The credit is about SEK 1,977. Destroy the lab when you stop for the day.

## Placeholders

- Autoscale numbers (`autoscale_cpu_out` 70, `autoscale_cpu_in` 30, `autoscale_window` PT5M, `autoscale_cooldown` PT5M, `autoscale_max` 8) are placeholders until Q3. Autoscale is off by default (`autoscale_enabled = false`).
- `viggen_jar_url` has no real value yet; Viggen itself is T05.
- The Viggen VMs get the JDBC URL but no database password (it would end up in VM user data). Next step: Entra ID login with the scale set's managed identity.

## Open questions (from the spec)

1. Q1 Cost cap per lab run (SEK)? Needs input from Rickard.
2. Q2 Load test tool: k6 (free, runs on our nodes) or Azure Load Testing (paid)?
3. Q3 Autoscale and retry numbers: threshold, time, min/max, retries.
4. Q4 LB: Azure Load Balancer vs Application Gateway vs own HAProxy VM. This code follows the spec's suggestion: HAProxy VM.

## Known limits (guess where marked)

- New Azure VNets may default to private subnets. The code sets `default_outbound_access_enabled = true` so Viggen can reach apt and the jar URL. If that stops working, a NAT gateway is needed (it costs money). I am guessing this still works in Sweden Central.
- The role assignment (HAProxy reads the group) needs Owner or User Access Administrator on the subscription. On a personal credit subscription you are Owner.
- With autoscale on, `terraform plan` can show a change in instance count after Azure has scaled. That is expected.
- `az/create.sh` uses `--default-outbound-access`, which needs a recent `az` version.
