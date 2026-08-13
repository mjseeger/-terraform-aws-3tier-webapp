# AWS 3-Tier Web Application – Infrastructure as Code with Terraform

This project provisions a classic **3-tier web application infrastructure** on AWS using **Terraform**, structured into reusable modules. It was built as a hands-on portfolio project to demonstrate practical Infrastructure as Code, cloud networking, and AWS security fundamentals.

## Architecture

```
                              Internet
                                 │
                          ┌──────▼───────┐
                          │  Internet GW │
                          └──────┬───────┘
                                 │
                    ┌────────────▼────────────┐
                    │   Public Subnets (2 AZ)  │
                    │  Application Load Balancer│
                    └────────────┬────────────┘
                                 │
                    ┌────────────▼────────────┐
                    │  Private App Subnets     │
                    │  Auto Scaling Group      │
                    │  (EC2 + Apache, t3.micro)│
                    └────────────┬────────────┘
                                 │
                    ┌────────────▼────────────┐
                    │  Private DB Subnets      │
                    │  RDS MySQL (db.t3.micro) │
                    └──────────────────────────┘
```

**Traffic flow:** Internet → ALB (public subnets) → Auto Scaling Group of EC2 instances (private app subnets) → RDS MySQL (private DB subnets). A single NAT Gateway allows the app tier to reach the internet (e.g. for OS updates) without being publicly reachable itself.

## What this demonstrates

- Modular Terraform structure (`network`, `compute`, `database` modules)
- VPC design with public/private subnet separation across 2 Availability Zones
- Least-privilege security groups (DB only reachable from app tier, app tier only reachable from ALB)
- Auto Scaling Group with a Launch Template and health-checked Load Balancer target group
- Remote-ready state structure (see "Remote State" section below)
- CI pipeline with GitHub Actions running `terraform fmt`, `validate`, and `plan` on every push

## Project structure

```
.
├── main.tf                  # Root module: wires network, compute, database together
├── variables.tf              # Root-level input variables
├── outputs.tf                 # ALB DNS name, RDS endpoint
├── terraform.tfvars.example  # Copy to terraform.tfvars and fill in real values
├── modules/
│   ├── network/               # VPC, subnets, IGW, NAT Gateway, route tables
│   ├── compute/                # ALB, Auto Scaling Group, Launch Template, security groups
│   └── database/                # RDS MySQL instance, DB subnet group, security group
└── .github/workflows/          # CI pipeline (fmt, validate, plan)
```

## Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/downloads) >= 1.5.0
- An AWS account with an IAM user that has programmatic access
- AWS CLI configured locally (`aws configure`)

## Usage

```bash
# 1. Clone the repository
git clone https://github.com/<your-username>/terraform-aws-3tier-webapp.git
cd terraform-aws-3tier-webapp

# 2. Copy the example variables file and set your own values (never commit this file)
cp terraform.tfvars.example terraform.tfvars

# 3. Initialize Terraform (downloads the AWS provider)
terraform init

# 4. See what will be created
terraform plan

# 5. Apply
terraform apply

# 6. When you're done, tear everything down to avoid ongoing AWS costs
terraform destroy
```

After `apply` finishes, open the `alb_dns_name` output value in your browser — you should see a simple "Hello from ..." page served by the EC2 instance behind the load balancer.

## Cost note

This project is designed to fit within the AWS Free Tier where possible (`t3.micro` / `db.t3.micro`), but a **NAT Gateway and an RDS instance are not fully free** and will incur small hourly charges. Run `terraform destroy` when you're done experimenting.

## Remote state (optional next step)

By default this project uses local state. For a production setup, state would be moved to an S3 backend with DynamoDB locking:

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

## License

MIT
