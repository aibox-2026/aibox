"""pick: from probe.sh's output, pick the largest model that fits in memory and is predicted to reach the target speed.

Usage: python3 -I pick.py <probe output file> [target tokens/s, default 5]
Predicted speed = efficiency x read speed / bytes read per token (both from models.tsv, measured).
Memory: file size + 2 GB of headroom must be at most 75 % of physical memory.
The KV cache is assumed to fit in the 2 GB of headroom (an assumption for the default context, not measured for every model).
"""
import os
import sys

# models.tsv: name, file bytes, bytes read per token, efficiency, sha256, url (shared with fetch.sh)
TSV = os.path.join(os.path.dirname(os.path.abspath(__file__)), "models.tsv")
CANDIDATES = []
for i, row in enumerate(open(TSV, encoding="utf-8")):
    if i == 0:
        continue
    f = row.rstrip("\n").split("\t")
    CANDIDATES.append((f[0], int(f[1]), int(f[2]), float(f[3])))


def main():
    probe = {}
    for line in open(sys.argv[1]):
        line = line.strip()
        if line.startswith(("cpu=", "power=", "macos=")):  # values that contain spaces
            k, v = line.split("=", 1)
            probe[k] = v
            continue
        for kv in line.split():
            if "=" in kv:
                k, v = kv.split("=", 1)
                probe[k] = v
    target = float(sys.argv[2]) if len(sys.argv) > 2 else 5.0
    bw = float(probe["read_GB_s"]) * 1e9
    budget = 0.75 * int(probe["mem_bytes"])
    print("read speed %.1f GB/s, memory budget %.1f GB, target %.1f tokens/s (power: %s)"
          % (bw / 1e9, budget / 1e9, target, probe["power"]))
    best = None
    for name, size, read, eff in CANDIDATES:
        fits = size + 2e9 <= budget
        tps = eff * bw / read
        ok = fits and tps >= target
        print("  %-22s %5.1f GB  predicted %5.2f tokens/s  %s" % (
            name, size / 1e9, tps, "candidate" if ok else ("does not fit in memory" if not fits else "below target")))
        if ok and (best is None or size > best[1]):
            best = (name, size)
    if best is None:
        print("no model fits")
        sys.exit(1)
    print("picked: " + best[0])


main()
