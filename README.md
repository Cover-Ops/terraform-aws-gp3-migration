# gp2 to gp3 migration report

A CoverOps Marketplace kit. gp3 EBS volumes cost about **20% less per GB than gp2** and give at least the same baseline speed, but nothing converts old volumes for you. Every Monday this kit emails the gp2 volumes in the regions you name, with the gp3 settings that keep their performance and the **monthly saving for each, in US$ and rupees**. It only reports: volumes are converted only after you set `modify_volumes = true`. Terraform ≥ 1.6 or OpenTofu ≥ 1.6, AWS provider 6.x. Apache 2.0.

> Status: **v0.1.0, tested on 2026-12-05**: applied, re-planned with no changes and destroyed on a sandbox AWS account (ap-south-1), nothing left behind. Run `terraform plan` before you apply it to your account.

## What it creates

| Resource | Why | Cost |
|---|---|---|
| Lambda function (Python, arm64, 128 MB) | Lists gp2 volumes and prices the switch; converts only if you opt in | Free tier (one short run a week) |
| IAM role: read volumes; `ec2:ModifyVolume` only with `modify_volumes = true` and never on volumes with the skip tag | Least privilege | Free |
| SNS topic + email subscription per address | Delivers the report | Free tier |
| EventBridge Scheduler schedule, Mondays 09:00 IST | Runs it weekly | Free |
| CloudWatch log group, 30 days | Each run's report | Free tier |

**Estimated monthly cost: ₹0** (estimate, at AWS list prices: everything is inside the free tiers). The saving: 1 TB of gp2 in Mumbai is about US$114 a month; as gp3 about US$91.

## Mandatory tags
Everything the kit creates carries `Project`, `Environment`, `Owner`, `CostCentre`, `ManagedBy` and `Kit`.

## Before you apply
- Keep `modify_volumes = false` for the first weeks and read the report.
- Tag any volume that must stay gp2 with `gp3-migration-skip` (any value): it is never reported or converted.
- Before converting: a volume can be modified once every 6 hours, and the change runs online while the volume stays in use (it can take hours for large ones). Large gp2 volumes get provisioned gp3 IOPS and throughput to keep their baseline; the report counts that cost.
- Each email address gets an AWS subscription email: confirm it, or no report arrives.

## Use

```hcl
module "gp3_migration" {
  source = "github.com/Cover-Ops/terraform-aws-gp3-migration?ref=v0.1.0"

  project       = "acme"
  environment   = "production"
  owner         = "platform@acme.example"
  report_emails = ["platform@acme.example"]
  regions       = ["ap-south-1"]
}
```

Full example: [`examples/basic`](examples/basic).

## Inputs

| Name | Description | Default |
|---|---|---|
| `project` | Short name of the product or company, used in names and the Project tag (lowercase, digits, hyphens). | required |
| `environment` | Which environment this is: production, staging or development. | required |
| `owner` | Who answers for spend on what this kit manages: a team or a person's email. Goes in the Owner tag. | required |
| `cost_centre` | Cost centre or budget line for the CostCentre tag, e.g. engineering. | `engineering` |
| `report_emails` | Who gets the weekly report. Each address must confirm the AWS subscription email once. | required |
| `regions` | Regions to check, e.g. ["ap-south-1", "ap-south-2"]. [] means the region the kit is applied in. | `[]` |
| `modify_volumes` | Convert the reported gp2 volumes to gp3 (online, no downtime, cannot be undone for 6 hours). false only reports. | `false` |
| `skip_tag_key` | Volumes carrying this tag key are never reported or converted. | `gp3-migration-skip` |
| `prices_usd` | EBS list prices in US$ a month used for the saving: per GB of gp2 and gp3, per gp3 IOPS above 3,000 and per MB/s above 125. Defaults are us-east-1; ap-south-1 is about 14% higher. | `{ gp2_gb = 0.10, gp3_gb = 0.08, gp3_iops = 0.005, gp3_mbps = 0.04 }` |
| `usd_to_inr` | Rupees per US dollar, for the rupee figure in the report. | `85` |
| `schedule` | When the report runs (EventBridge Scheduler expression, Asia/Kolkata time). | `cron(0 9 ? * MON *)` |
| `extra_tags` | More tags to add to everything this kit creates. | `{}` |

## Outputs
`tags`, `function_name`, `report_topic_arn`.

## Before you destroy
Destroy stops the reports. Volumes already converted stay gp3; nothing is changed back.

## Good to know
- Prices are list prices you can set in `prices_usd`; the defaults are us-east-1. For Mumbai use roughly `{ gp2_gb = 0.114, gp3_gb = 0.0912, gp3_iops = 0.0057, gp3_mbps = 0.0456 }` (check the EBS pricing page).
- gp2 volumes above 1 TB with burst-heavy workloads: check CloudWatch `VolumeReadOps`/`VolumeWriteOps` before converting.
- `python test_gp3report.py` checks the sizing and saving logic offline.

## Support
Open an issue on GitHub. Want Coverops engineers to apply it for you? See the setup service on marketplace.coverops.dev.
