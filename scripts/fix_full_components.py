import json
import os
import re
import subprocess
import sys

ROOT = "/home/openharmony"
CONFIG = os.path.join(ROOT, "vendor/ohemu/qemu_arm64_full/config.json")
ERROR_LOG = os.path.join(ROOT, "out/qemu-arm-linux/error.log")
PART_SUBSYSTEM = os.path.join(
    ROOT, "out/qemu-arm-linux/build_configs/parts_info/part_subsystem.json"
)
BUILD_LOG = os.path.join(ROOT, "test_build_full.log")
STATUS = os.path.join(ROOT, "test_build_full.rc")
CMD = [
    "./prebuilts/python/linux-x86/3.11.4/bin/python3",
    "build/hb/main.py",
    "build",
    "--product-name",
    "qemu-arm64-linux-full",
    "--no-prebuilt-sdk=true",
    "--prebuilt-sdk=true",
    "--load-test-config=false",
    "--skip-partlist-check=true",
    "--ninja-args=-j20",
    "--gn-args",
    'linux_kernel_version="linux-5.10"',
]

def add_component(comp, subsystem):
    with open(CONFIG, "r", encoding="utf-8") as f:
        cfg = json.load(f)
    for sub in cfg["subsystems"]:
        if sub["subsystem"] == subsystem:
            for c in sub["components"]:
                if c["component"] == comp:
                    return False
            sub["components"].append({"component": comp, "features": []})
            break
    else:
        cfg["subsystems"].append(
            {"subsystem": subsystem, "components": [{"component": comp, "features": []}]}
        )
    with open(CONFIG, "w", encoding="utf-8") as f:
        json.dump(cfg, f, indent=2)
        f.write("\n")
    os.chmod(CONFIG, 0o644)
    return True

env = os.environ.copy()
env["HB_REUSE_SUBSYSTEM_SCAN"] = "1"

for iteration in range(1, 101):
    print(f"=== ITERATION {iteration} ===", flush=True)
    try:
        os.remove(ERROR_LOG)
    except FileNotFoundError:
        pass
    try:
        os.remove(STATUS)
    except FileNotFoundError:
        pass
    with open(BUILD_LOG, "w", encoding="utf-8") as logf:
        p = subprocess.run(CMD, cwd=ROOT, env=env, stdout=logf, stderr=subprocess.STDOUT)
    print(f"iteration {iteration} rc={p.returncode}", flush=True)
    if p.returncode == 0:
        with open(STATUS, "w") as f:
            f.write("0")
        print("BUILD SUCCEEDED", flush=True)
        sys.exit(0)

    text = ""
    if os.path.isfile(ERROR_LOG):
        with open(ERROR_LOG, "r", encoding="utf-8", errors="replace") as f:
            text = f.read()
    m = re.search(r"OHOS component : \(([^)]+)\) not found", text)
    if not m:
        print("No missing-component GN error; stopping.", flush=True)
        with open(STATUS, "w") as f:
            f.write(str(p.returncode))
        sys.exit(p.returncode if p.returncode else 1)
    comp = m.group(1)
    with open(PART_SUBSYSTEM, "r", encoding="utf-8") as f:
        ps = json.load(f)
    subsystem = ps.get(comp)
    if not subsystem:
        print(f"Unknown subsystem for component {comp}; stopping.", flush=True)
        with open(STATUS, "w") as f:
            f.write(str(p.returncode))
        sys.exit(1)
    print(f"adding {subsystem}:{comp}", flush=True)
    if not add_component(comp, subsystem):
        print(f"Component {comp} already present; stopping to avoid loop.", flush=True)
        with open(STATUS, "w") as f:
            f.write(str(p.returncode))
        sys.exit(1)

with open(STATUS, "w") as f:
    f.write("loop limit reached")
sys.exit(1)
