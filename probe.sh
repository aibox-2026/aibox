#!/bin/sh
# probe: print this Mac's CPU, memory and power source, and how fast it reads memory.
# Read speed is not measured with a separate benchmark: it is a small model's generation speed
# times the bytes read per token (for a dense model, the file size).
# Usage: sh probe.sh <path to llama-bench> <a small dense GGUF, e.g. Qwen3.5 0.8B Q8_0>
set -eu
B=$1
M=$2
th=$(/usr/sbin/sysctl -n hw.logicalcpu)
echo "cpu=$(/usr/sbin/sysctl -n machdep.cpu.brand_string)"
echo "cores=$(/usr/sbin/sysctl -n hw.physicalcpu) threads=$th"
echo "mem_bytes=$(/usr/sbin/sysctl -n hw.memsize)"
echo "macos=$(/usr/bin/sw_vers -productVersion)"
echo "power=$(/usr/bin/pmset -g batt | /usr/bin/head -1 | /usr/bin/sed "s/.*'\(.*\)'.*/\1/")"
size=$(/usr/bin/stat -f %z "$M")
ts=$("$B" -m "$M" -p 0 -n 32 -r 1 -t "$th" -o jsonl 2>/dev/null | /usr/bin/sed -n 's/.*"avg_ts": \([0-9.]*\).*/\1/p' | /usr/bin/tail -1)
if [ -z "$ts" ]; then echo "error: could not read a speed from llama-bench" >&2; exit 1; fi
echo "tg_tok_s=$ts model_bytes=$size"
/usr/bin/awk -v t="$ts" -v s="$size" 'BEGIN { printf "read_GB_s=%.1f\n", t * s / 1e9 }'
