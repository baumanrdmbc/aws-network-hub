# AWS network hub

Production and staging both need a private path to a shared service. They also need outbound HTTPS for management. Giving all three VPCs a common transit route table would make it easy to accidentally connect staging to production. This lab gives each attachment its own ingress routing policy and tests the resulting paths in both directions.

```mermaid
flowchart TD
    P["Production · 10.41.0.0/16"] --> T["Transit Gateway"]
    S["Staging · 10.42.0.0/16"] --> T
    T --> H["Hub · 10.40.0.0/16"]
    H --> A["Private service probe"]
    H --> N["NAT gateway"]
    N --> I["Internet gateway"]
    I --> M["Regional Systems Manager endpoints"]
```

Arrows show traffic toward the shared service or internet. Return traffic from the NAT subnet has its own routes back to both spokes. Each VPC spans two availability zones and contains one private EC2 probe. The hub serves as the inspection-network attachment point. Packet inspection would require adding a firewall.

### Expected reachability

| Source | Destination | Expected result | Reason |
|---|---|---|---|
| Production or staging | Hub probe | Echo reply | Hub /16 takes precedence over the 10/8 blackhole |
| Hub probe | Either spoke | Echo reply | Hub transit table has an explicit route to each spoke |
| Production | Staging | No echo reply | Production transit table discards unlisted 10/8 traffic |
| Staging | Production | No echo reply | Staging has the same isolation policy |
| Each probe | Systems Manager | Connected | HTTPS uses the hub NAT and the matching return route |

The probe security groups permit ICMP from the lab address range in both environments. A working hub round trip is the positive control. Removing ICMP permissions from every instance would fail that control.

### Run the checks

**Start here.** From a clone, run `make check`. It needs Terraform 1.12.2, GNU Make, Python 3, and network access for the AWS provider download. It formats nothing, validates both Terraform roots, runs six mock-provider scenarios, and tests the Python verifier. It requires no AWS credentials and creates no billable resources.

**For a live demo**, use a disposable AWS account with VPC, EC2, IAM, RAM (cross-account only) and SSM permissions, plus the AWS CLI v2. The default region is Ohio. Terraform and the verifier inherit the same AWS CLI credentials. Keep the working directory and its local state until teardown.

```sh
aws sts get-caller-identity
make plan       # review resources and account before deploying
make deploy     # interactive confirmation starts billing
make verify     # prints SSM status and all six directed round trips
make destroy    # run even if verification failed
terraform state list
```

After a successful destroy the last command prints no managed resources. After an interrupted apply or destroy, rerun destroy from the same directory with the same account profiles. Keep raw state, plans and live command output out of the public repo.

For a terminal session, install the Session Manager plugin. In single-account mode use:

```sh
aws ssm start-session --region "$(terraform output -json lab | jq -r .region)" \
  --target "$(terraform output -json lab | jq -r .probes.prod.id)"
```

### Trace a missing return route

1. Run the healthy demo and save its `make verify` output locally. All six directed checks should match the table.
2. Run `terraform apply -var='omit_prod_return_route=true'`. Review the plan. It should remove one route, the hub /16 in the production transit table.
3. From the hub, send a ping to production. The request can reach the production probe. Its reply now matches the less-specific 10/8 blackhole. Both hub–production round trips should time out. Hub–staging and SSM should still work. Run `make verify` to check the fault expectations.
4. Inspect the production table in **VPC → Transit Gateway Route Tables → Routes**. Compare it with staging. Run `terraform apply` with the default variables and `make verify` again. Finish with `make destroy`.

Terraform exposes the table IDs in `terraform output -json lab`. These are expected outcomes for the exercise. A live run is needed before reporting an observed outage or recovery time.

### Account layout

The default runs three VPCs in **one account**. For real account boundaries, set `multi_account = true` and configure AWS CLI profiles for three distinct accounts in the same organization. The hub account owns the Transit Gateway, route policy, NAT, and RAM share. Each spoke account owns its VPC and probe. The two selected availability zone IDs must be accessible to all three accounts.

```hcl
# terraform.tfvars, local only
multi_account = true
profiles = {
  hub   = "lab-shared-services"
  prod  = "lab-production"
  stage = "lab-staging"
}
```

Enable RAM sharing within your organization first. The optional [organization baseline](organization/README.md) provisions member accounts, SCPs and Identity Center audit access separately. An existing sandbox organization with the required accounts can use the network root directly.

### Cost

Budget **about $0.24/hour**, **$0.94 for four hours** or **$171 for a 730-hour month** at the illustrative Ohio rates below, before traffic, taxes, cross-AZ transfer or surplus CPU credits. Hourly minimums and provisioning time affect short runs.

| Item | Quantity and assumed price | 730 hours |
|---|---:|---:|
| Transit Gateway VPC attachments | 3 × $0.05/hour | $109.50 |
| NAT gateway | 1 × $0.045/hour | $32.85 |
| Public IPv4 on NAT | 1 × $0.005/hour | $3.65 |
| Linux t3.micro | 3 × $0.0104/hour | $22.78 |
| gp3 root disks | 24 GB × $0.08/GB-month | $1.92 |

Run `make cost` with a configured Infracost CLI to generate an estimate for your configuration. Compare its skipped and usage-dependent items with this table. The table is a manual estimate. A $5 ceiling depends on how long resources run and how much traffic they process.

[Transit Gateway rates](https://aws.amazon.com/transit-gateway/pricing/) · [NAT and IPv4 rates](https://aws.amazon.com/vpc/pricing/) · [EC2 pricing](https://aws.amazon.com/ec2/pricing/on-demand/) · [EBS pricing](https://aws.amazon.com/ebs/pricing/)

See [design decisions](DECISIONS.md) for the trade-offs behind the topology.
