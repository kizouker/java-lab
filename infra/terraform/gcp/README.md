# GCP (stub)

Not built. Only the shape, so the lab is not locked to Azure (PL-REQ-040, T18).

Same inputs as `../azure`: `viggen_count`, `active_color`, `lb_strategy` (plus `standby_count`, `viggen_jar_url`).
The cloud-neutral parts (subnet plan, Viggen cloud-init, `haproxy.cfg`, `haproxy-set`) come from `../modules/lab`.

| Azure (built) | GCP (would be) |
|---|---|
| Resource group `rg-perflab` | One project, or labels `project=perflab` |
| VNet + 4 subnets | VPC + 4 subnets, same CIDRs |
| NSG per subnet | Firewall rules with network tags |
| VM Scale Set blue / green | Managed instance group (MIG) blue / green, from an instance template with the same cloud-init |
| HAProxy VM + public IP | HAProxy VM, or external HTTP(S) Load Balancer with two backend services |
| HAProxy discovery (ARM API) | List MIG instances with the Compute API |
| Azure SQL serverless + private endpoint | Cloud SQL, private IP (Private Service Access) |
| Autoscale setting (CPU) | MIG autoscaler (CPU target) |

Check that it is valid (offline, no Google account needed):

```
terraform init -backend=false
```

```
terraform validate
```
