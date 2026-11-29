# AWS (stub)

Not built. Only the shape, so the lab is not locked to Azure (PL-REQ-040, T18).

Same inputs as `../azure`: `viggen_count`, `active_color`, `lb_strategy` (plus `standby_count`, `viggen_jar_url`).
The cloud-neutral parts (subnet plan, Viggen cloud-init, `haproxy.cfg`, `haproxy-set`) come from `../modules/lab`.

| Azure (built) | AWS (would be) |
|---|---|
| Resource group `rg-perflab` | Tags `project=perflab` (and a resource group by tag) |
| VNet + 4 subnets | VPC + 4 subnets, same CIDRs |
| NSG per subnet | Security groups (and NACLs if needed) |
| VM Scale Set blue / green | Auto Scaling group (ASG) blue / green, from a launch template with the same cloud-init |
| HAProxy VM + public IP | HAProxy EC2 with an Elastic IP, or ALB with two target groups |
| HAProxy discovery (ARM API) | `DescribeInstances` by ASG tag (instance role) |
| Azure SQL serverless + private endpoint | RDS for SQL Server (or PostgreSQL) in a private subnet |
| Autoscale setting (CPU) | ASG target tracking policy (CPU) |

Check that it is valid (offline, no AWS account needed):

```
terraform init -backend=false
```

```
terraform validate
```
