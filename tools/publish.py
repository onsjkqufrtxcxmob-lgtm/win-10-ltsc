"""Verify each private staging ref before attaching its bytes to the draft."""
import json, os, pathlib, subprocess, tempfile, hashlib, re, time
from pathlib import Path
repo = os.environ["GH_REPO"]
tag = os.environ["RELEASE_TAG"]
data = json.loads(Path("assets.json").read_text(encoding="ascii"))
def run(*args):
    return subprocess.check_output(args, text=True).strip()
def assets():
    release=json.loads(run("gh","api",f"repos/{repo}/releases/480376037"))
    if not release["draft"] or release["tag_name"]!=tag:
        raise RuntimeError("The designated release is not a draft")
    return {a["name"]:a for a in release["assets"]}
def validate(rec, asset):
    if asset["state"]!="uploaded" or asset["size"]!=rec["size"] or asset["digest"].lower()!="sha256:"+rec["sha256"].lower():
        raise ValueError("Wrong size or digest: "+rec["name"])
    print("Confirmed",rec["name"],asset["digest"],flush=True)
def publish(rec):
    name=rec["name"]
    if not re.fullmatch(r"data-(?:system|start|end)-[0-9]{2}\.bin|LTSC-Downloader\.exe|LTSC-Docs\.zip",name):
        raise ValueError(name)
    exists=assets().get(name)
    if exists:
        validate(rec,exists)
        return
    ref="refs/heads/transfer-"+rec["sha256"][:16].lower()
    run("git","fetch","-q","--no-tags","--depth=1","origin",ref)
    entries=run("git","ls-tree","--name-only","FETCH_HEAD").splitlines()
    if not 1<=len(entries)<=20 or any(n!=f"p{i:03d}" for i,n in enumerate(entries)):
        raise ValueError("Unexpected staging contents")
    with tempfile.TemporaryDirectory() as d:
        f=Path(d)/name
        h=hashlib.sha256()
        with f.open("wb") as dst:
            for item in entries:
                b=subprocess.check_output(["git","cat-file","blob","FETCH_HEAD:"+item])
                dst.write(b)
                h.update(b)
        if f.stat().st_size!=rec["size"] or h.hexdigest().upper()!=rec["sha256"]:
            raise ValueError("Staging integrity mismatch")
        subprocess.run(["gh","release","upload",tag,str(f)],check=True)
        validate(rec,assets()[name])
if os.environ["MODE"]=="data":
    for index in os.environ["BATCH"].split(","):
        if not index.isdigit() or not 1<=int(index)<=len(data["parts"]):
            raise ValueError("Invalid asset number")
        publish(data["parts"][int(index)-1])
else:
    for item in json.loads(Path("downloads.json").read_text(encoding="ascii")):
        publish(item)
