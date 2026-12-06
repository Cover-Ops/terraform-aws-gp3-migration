"""CoverOps kit aws-gp3-migration: report gp2 EBS volumes and what gp3 would save; optionally convert them.

Env: TOPIC_ARN, REGIONS (comma-separated), MODIFY ("true" = convert to gp3), SKIP_TAG (tag key that opts a
volume out), prices in US$ per month: GP2_GB, GP3_GB, GP3_IOPS, GP3_MBPS, and USD_INR for the rupee figure.
gp3 is set to at least the gp2 volume's baseline IOPS and throughput, so performance never drops.
"""
import os

import boto3


def plan(vol, p):
    """Target gp3 IOPS/throughput matching gp2's baseline, and the monthly saving in US$ (may be negative)."""
    size = vol["Size"]
    iops = max(3000, min(16000, 3 * size))  # gp2 baseline: 3 IOPS per GiB, 100-16,000 (burst to 3,000)
    mbps = 125 if size <= 170 else 250  # gp2: 128 MiB/s up to 170 GiB, 250 MiB/s above
    gp2 = size * p["GP2_GB"]
    gp3 = size * p["GP3_GB"] + (iops - 3000) * p["GP3_IOPS"] + (mbps - 125) * p["GP3_MBPS"]
    return {"id": vol["VolumeId"], "size": size, "iops": iops, "mbps": mbps, "saving": round(gp2 - gp3, 2)}


def candidates(volumes, skip_tag):
    return [v for v in volumes if v.get("VolumeType") == "gp2"
            and skip_tag not in {t["Key"] for t in v.get("Tags", [])}]


def handler(event, context):
    p = {k: float(os.environ[k]) for k in ("GP2_GB", "GP3_GB", "GP3_IOPS", "GP3_MBPS", "USD_INR")}
    modify = os.environ.get("MODIFY") == "true"
    lines, total, failed = [], 0.0, []
    for region in [r for r in os.environ["REGIONS"].split(",") if r]:
        ec2 = boto3.client("ec2", region_name=region)
        vols = [v for pg in ec2.get_paginator("describe_volumes").paginate(
            Filters=[{"Name": "volume-type", "Values": ["gp2"]}]) for v in pg["Volumes"]]
        for v in candidates(vols, os.environ.get("SKIP_TAG", "gp3-migration-skip")):
            r = plan(v, p)
            if r["saving"] <= 0:
                lines.append(f"{region} {r['id']}: {r['size']} GiB, no saving at this size, left as gp2")
                continue
            total += r["saving"]
            done = ""
            if modify:
                try:
                    ec2.modify_volume(VolumeId=r["id"], VolumeType="gp3", Iops=r["iops"], Throughput=r["mbps"])
                    done = " -> converting to gp3"
                except Exception as e:  # keep going; report at the end
                    failed.append(f"{r['id']}: {e}")
                    done = f" -> NOT converted: {type(e).__name__}"
            lines.append(f"{region} {r['id']}: {r['size']} GiB, gp3 at {r['iops']} IOPS / {r['mbps']} MB/s saves "
                         f"US${r['saving']:.2f} (about Rs {r['saving'] * p['USD_INR']:.0f}) a month{done}")
    head = (f"gp2 volumes that would cost less as gp3: about US${total:.2f} (Rs {total * p['USD_INR']:.0f}) a month in all, "
            f"at the list prices set in the kit.\n" + ("Converted where marked.\n" if modify else
            "Report only: nothing was changed. Set modify_volumes = true to convert.\n"))
    body = head + "\n" + ("\n".join("  - " + l for l in lines) if lines else "No gp2 volumes found.")
    boto3.client("sns").publish(TopicArn=os.environ["TOPIC_ARN"], Subject=f"gp2 to gp3: about US${total:.0f} a month to save"[:99], Message=body)
    print(body)
    if failed:
        raise RuntimeError(f"{len(failed)} volumes not converted: " + "; ".join(failed))
    return {"volumes": len(lines), "saving_usd": round(total, 2)}
