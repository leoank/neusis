"""oppy's site data, from its evaluated configuration, as the example's site.nix."""
import json, re, sys

site = json.load(open(sys.argv[1]))["site"]
lab = json.load(open(sys.argv[1]))["values"]
nets = site["network"].values()
bond = next(n for n in nets if str(n["match"].get("Name", "")).startswith("bond"))
link = next(n for n in nets if "Address" in n["network"] and n is not bond)
macs = [n["match"]["MACAddress"] for n in nets if n["network"].get("Bond")]
disks = {k: v for k, v in site["disks"].items() if v != site["disks"]["ssd00"]}
many = lambda v: v if isinstance(v, list) else [v]


def nix(v):
    if isinstance(v, dict):
        return "{ " + " ".join(f"{k} = {nix(x)};" for k, x in v.items()) + " }"
    if isinstance(v, list):
        return "[ " + " ".join(map(nix, v)) + " ]"
    return json.dumps(v)


print(nix({
    "hostName": site["hostName"],
    "hostId": site["hostId"],
    "timeZone": site["timeZone"],
    "systemDisk": site["disks"]["ssd00"],
    "pool": {"name": "work", "mode": lab["pool.mode"] or "stripe", "disks": disks},
    "group": {"name": "imaging", "gid": lab["group.imaging"]},
    "nvidiaBranch": lab["nvidia"]["branch"],
    "iommu": next(p.split("_")[0] for p in lab["boot.kernelParams"] if p.endswith("_iommu=on")),
    "bond": {
        "name": bond["match"]["Name"],
        "macs": macs,
        "address": many(bond["network"]["Address"])[0],
        "gateway": many(bond["network"]["Gateway"])[0],
        "dns": many(bond["network"]["DNS"]),
    },
    "link": {
        "interface": link["match"]["Name"],
        "address": many(link["network"]["Address"])[0],
        "guid": site["guids"][0],
        "peer": re.search(r"^\S+\s+([0-9.]+)\(", site["exports"]).group(1),
    },
    "idmapDomain": site["idmapDomain"],
}))
