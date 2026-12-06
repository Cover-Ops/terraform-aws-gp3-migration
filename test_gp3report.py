# Offline check of the sizing and saving logic: python test_gp3report.py (or pytest)
import sys
import types

sys.modules.setdefault("boto3", types.SimpleNamespace(client=None))
from gp3report import candidates, plan  # noqa: E402

P = {"GP2_GB": 0.10, "GP3_GB": 0.08, "GP3_IOPS": 0.005, "GP3_MBPS": 0.04}


def test_small_volume_saves_twenty_percent():
    r = plan({"VolumeId": "vol-1", "Size": 100}, P)
    assert (r["iops"], r["mbps"]) == (3000, 125)
    assert r["saving"] == 2.0  # 100 GiB: US$10 -> US$8


def test_large_volume_keeps_gp2_performance():
    r = plan({"VolumeId": "vol-2", "Size": 2000}, P)
    assert (r["iops"], r["mbps"]) == (6000, 250)  # 3 IOPS per GiB, 250 MB/s
    assert r["saving"] == round(200 - (160 + 3000 * 0.005 + 125 * 0.04), 2)


def test_iops_capped():
    assert plan({"VolumeId": "v", "Size": 16000}, P)["iops"] == 16000


def test_skip_tag_and_type():
    vols = [{"VolumeId": "a", "VolumeType": "gp2"}, {"VolumeId": "b", "VolumeType": "gp3"},
            {"VolumeId": "c", "VolumeType": "gp2", "Tags": [{"Key": "gp3-migration-skip", "Value": "yes"}]}]
    assert [v["VolumeId"] for v in candidates(vols, "gp3-migration-skip")] == ["a"]


if __name__ == "__main__":
    test_small_volume_saves_twenty_percent(); test_large_volume_keeps_gp2_performance(); test_iops_capped(); test_skip_tag_and_type()
    print("ok")
