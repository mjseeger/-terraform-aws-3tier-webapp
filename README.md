# AWS 3-Tier Web Application — Infrastructure as Code with Terraform

A modular Terraform configuration that provisions a classic **three-tier web application** on AWS:
a public load balancer, an auto-scaling application tier in private subnets, and a MySQL database
with no route to the internet at all.

Built as a hands-on portfolio project — **deployed, verified, and torn down**, not just written.
The screenshots below are from an actual `terraform apply` run.

## Architecture

```
                              Internet
                                 │
                          ┌──────▼───────┐
                          │  Internet GW │
                          └──────┬───────┘
                                 │
                    ┌────────────▼─────────────┐
                    │  Public subnets (2 AZs)  │
                    │ Application Load Balancer│
                    └────────────┬─────────────┘
                                 │  HTTP :80, ALB security group only
                    ┌────────────▼─────────────┐
                    │  Private app subnets     │
                    │  Auto Scaling Group      │
                    │  2–4 × t3.micro + Apache │
                    └────────────┬─────────────┘
                                 │  MySQL :3306, app security group only
                    ┌────────────▼─────────────┐
                    │  Private DB subnets      │
                    │  RDS MySQL (db.t3.micro) │
                    └──────────────────────────┘
```

Six subnets across two Availability Zones (`eu-central-1a` / `eu-central-1b`), three per zone.
A single NAT Gateway lets the app tier reach the internet for package installs without being
reachable from it.

## What this demonstrates

- **Modular Terraform** — separate `network`, `compute` and `database` modules wired together in a
  root module, rather than one flat `main.tf`
- **Real network segmentation** — the EC2 instances have no public IP at all (see screenshot below);
  traffic only reaches them through the load balancer
- **Least-privilege security groups** — the app tier accepts traffic only from the ALB's security
  group, the database only from the app tier's. Not CIDR ranges: security group references, so the
  rules stay correct when instances change
- **Multi-AZ by design** — subnets, ASG and RDS subnet group all span two Availability Zones
- **Health-checked auto scaling** — ASG uses `health_check_type = "ELB"`, so an instance that stops
  answering HTTP is replaced, not just one whose kernel is still alive
- **Reproducibility** — the whole stack comes up from `terraform apply` in about five minutes and
  disappears completely with `terraform destroy`

## Project structure

```
.
├── main.tf                     # Root module: wires the three modules together
├── variables.tf                # Region, sizing, credentials
├── outputs.tf                  # ALB DNS name, RDS endpoint
├── terraform.tfvars.example    # Copy to terraform.tfvars and fill in
├── modules/
│   ├── network/                # VPC, 6 subnets, IGW, NAT Gateway, route tables
│   ├── compute/                # ALB, target group, launch template, ASG, security groups
│   └── database/               # RDS MySQL, DB subnet group, security group
└── .github/workflows/          # CI: fmt, validate, plan on every push
```

## Deployment walkthrough

### 1. Plan

`terraform plan` reports 28 resources to create, and the two outputs that will only be known
afterwards:

![Terraform plan](docs/terraform-plan.webq)

### 2. Apply, then check the load balancer

After roughly five minutes the ALB answers. The page prints the hostname of whichever instance
handled the request:

![Application in the browser](docs/alb-browser.webp)

Note the address: `ip-10-0-11-15` is a **private** address inside the VPC. The server answering
this request is not reachable from the internet.

### 3. Change one value, apply again

The Auto Scaling Group initially ran a single instance, so there was nothing to load balance.
Raising `desired_capacity` to 2 shows the part of Terraform that matters day to day — it changes
only what differs, leaving the other 27 resources untouched:

![Terraform plan showing one change](docs/terraform-plan-change.webp)

### 4. Verify load balancing

Ten requests, alternating cleanly between the two instances — one in each Availability Zone:

![Load balancing across two instances](docs/load-balancing.webp)

## The deployed infrastructure

### Network layout

Six subnets over two AZs, with the private route table pointing at the NAT Gateway and only the
public route table reaching the Internet Gateway:

![VPC resource map](docs/vpc-resource-map.webp)

### Auto Scaling Group and target health

Two of two instances healthy, spread across two Availability Zones:

![Auto Scaling Group](docs/asg.webp)

![Target group health](docs/target-group.webp)

### Instances have no public IP

This is the point of the whole exercise. Both instances are running and serving traffic, and both
have an empty **Public IPv4 address** column:

![EC2 instances without public IPs](docs/instances.webp)

### Database

RDS MySQL in the private DB subnets, not publicly accessible:

![RDS instance](docs/rds.webp)

## Usage

### Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/downloads) ≥ 1.5
- An AWS account and an IAM user with programmatic access (not the root account)
- AWS CLI configured (`aws configure`)

### Deploy

```bash
git clone https://github.com/mjseeger/terraform-aws-3tier-webapp.git
cd terraform-aws-3tier-webapp

# Set your own values — this file is gitignored and must never be committed
cp terraform.tfvars.example terraform.tfvars

terraform init
terraform plan
terraform apply
```

When it finishes, open the `alb_dns_name` output in a browser. Use **http**, not https — there is
no TLS listener (see "Known limitations").

### Tear down

```bash
terraform destroy
```

Then check **EC2 → Elastic IPs** in the console. An Elastic IP that is allocated but not attached
still costs money, and leftovers from earlier failed runs are not tracked in Terraform state.

## Cost

Designed to stay small, but **not free**: a NAT Gateway (~$0.045/h) and the RDS instance are outside
the free tier. `t3.micro` and `db.t3.micro` are free-tier eligible. Running the stack for an
afternoon costs well under €1; leaving it up for a month would be roughly €40. Always `destroy`.

## Known limitations

Things this deliberately does not do, and what would be needed for a production setup:

| Limitation | What production would need |
|---|---|
| HTTP only, no TLS | ACM certificate + HTTPS listener, HTTP redirected to HTTPS |
| Local state file | S3 backend with DynamoDB state locking (see below) |
| Single NAT Gateway | One per AZ — a NAT Gateway is a single point of failure per AZ |
| DB password in `terraform.tfvars` | AWS Secrets Manager or SSM Parameter Store |
| `skip_final_snapshot = true` | Final snapshots, automated backups, defined retention |
| Single-AZ RDS | `multi_az = true` for automatic failover |
| No storage encryption | `storage_encrypted = true` on the RDS instance |

## Remote state (next step)

State currently lives in a local file. For anything with more than one operator, it belongs in S3
with DynamoDB locking so two people can't apply simultaneously:

```hcl
terraform {
  backend "s3" {
    bucket         = "your-terraform-state-bucket"
    key            = "3tier-webapp/terraform.tfstate"
    region         = "eu-central-1"
    dynamodb_table = "terraform-locks"
    encrypt        = true
  }
}
```

## Notes from building this

Two things cost me time and are worth writing down:

**The ASG ran one instance, not two.** `desired_capacity` defaulted to 1 in the compute module and
the root module never overrode it. The load balancer looked broken — every request came back from
the same host — but it was behaving perfectly; there was simply nothing to balance. The root module
now sets the sizing explicitly instead of relying on module defaults.

**AWS resources are regional.** After deploying to `eu-central-1`, the VPC console showed only the
default VPC with `172.31.0.0/16` and no sign of anything I had built — because the console was
still set to a different region. Worth remembering before assuming a deployment failed.

## License

MIT
