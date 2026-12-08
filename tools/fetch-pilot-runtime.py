import argparse
import concurrent.futures
import hashlib
import pathlib
import re
import subprocess

parser = argparse.ArgumentParser()
parser.add_argument("index", type=pathlib.Path)
parser.add_argument("output", type=pathlib.Path)
args = parser.parse_args()
args.output.mkdir(parents=True, exist_ok=True)

packages = {}
for stanza in args.index.read_text(encoding="utf-8").split("\n\n"):
    record = dict(line.split(": ", 1) for line in stanza.splitlines()
                  if line and not line.startswith(" ") and ": " in line)
    if record.get("Architecture") in {"arm64", "all"} and record.get("Filename"):
        packages[record["Package"]] = record

# Use the device's glibc 2.36. The other exclusions are packaging services
# unnecessary for this isolated, temporary Wayland session.
system = {"libc6", "polkitd", "policykit-1", "swaybg", "debconf",
          "init-system-helpers", "lsb-base", "media-types", "mime-support"}
needed = set()
stack = ["sway", "seatd", "libegl-mesa0", "libgl1-mesa-dri",
         "python3.11-minimal", "libpython3.11-stdlib", "grim"]
while stack:
    name = stack.pop()
    if name in needed or name in system:
        continue
    package = packages[name]
    needed.add(name)
    dependencies = ",".join(package.get(field, "") for field in ("Depends", "Pre-Depends"))
    for clause in dependencies.split(","):
        names = [m.group(0) for term in clause.split("|")
                 if (m := re.match(r"[a-z0-9+.-]+", term.strip()))]
        dependency = next((item for item in names if item in system or item in packages), None)
        if dependency:
            stack.append(dependency)
        elif names:
            raise RuntimeError(f"{name}: cannot resolve {clause}")

def fetch(name):
    package = packages[name]
    path = args.output / pathlib.PurePosixPath(package["Filename"]).name
    def valid(p):
        return p.is_file() and hashlib.sha256(p.read_bytes()).hexdigest() == package["SHA256"]
    if not valid(path):
        staged = path.with_suffix(".part")
        for mirror in ("https://deb.debian.org/debian", "https://ftp.debian.org/debian", "https://mirrors.kernel.org/debian"):
            result = subprocess.run(["curl.exe", "-fLsS", "--connect-timeout", "8", "--max-time", "90",
                                     "-o", str(staged), f"{mirror}/{package['Filename']}"], check=False)
            if result.returncode == 0 and valid(staged):
                staged.replace(path)
                break
        else:
            raise RuntimeError(f"Could not verify {name} {package['Filename']}")
    return f"{name}\t{package['Version']}\t{package['SHA256']}\t{path.name}"

print(f"{len(needed)} ARM64 Debian packages", flush=True)
with concurrent.futures.ThreadPoolExecutor(max_workers=12) as pool:
    inventory = list(pool.map(fetch, sorted(needed)))
(args.output / "inventory.tsv").write_bytes(("\n".join(inventory) + "\n").encode("utf-8"))
print("All packages verified", flush=True)
