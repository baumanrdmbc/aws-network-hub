# Optional organization baseline

Use this root once in a dedicated, all-features AWS Organization. It creates a Network Lab OU, four child OUs, and four real member accounts. The existing management account stays at the organization root. An SCP attached to the lab OU restricts member-root actions and regional workloads. A one-hour IAM Identity Center permission set grants an existing group SecurityAudit access to the four member accounts.

Before planning, verify the management-account identity, enable the SCP policy type, and enable the organization's IAM Identity Center instance in the selected home region. Supply its existing group ID and four unused, deliverable email addresses in a local `terraform.tfvars`. The `account_emails` keys are `security`, `hub`, `prod`, and `stage`. Select the desired workload/home region using `region`. The network root should use the same region.

```sh
cd organization
aws sts get-caller-identity
terraform init
terraform plan
terraform apply
```

RAM organization sharing is an organization-wide setting. Review existing management of this setting before adoption. For an existing account hierarchy, use the network root directly or import the intended resources first. New accounts require billing setup and provisioning time. Set up CLI profiles with network deployment privileges separately from the audit group.

The region policy exempts listed global operations. Test changes in the dedicated OU before widening its scope. SCPs constrain member permissions, including member root, and do not restrict principals in the management account. A management-account administrator can detach the lab SCP for member-root recovery. The accounts have Terraform deletion protection. Retiring an AWS account requires its own account-closure process.

[Service control policies](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps.html) · [Resource sharing within an organization](https://docs.aws.amazon.com/ram/latest/userguide/getting-started-sharing.html)
