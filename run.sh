#!/bin/sh
# run: start the picked model as a llama-cli chat with settings tuned for an Intel Mac.
# Why these settings (measured on a 2017 MacBook Pro, i5-7360U, Qwen3.5 4B, llama.cpp b13129):
#   - Threads = logical cores (4 was fastest on the 2-core, 4-thread i5-7360U).
#   - Flash attention off: with 8,192 tokens in the context, generation is 1.31x faster
#     with 4 threads (1.38x with 2 threads). The default, auto, turns it on.
#   - Context defaults to 8,192 tokens (pass -c to change it).
#   - Thinking off: asked "What is 17 times 23?", the 4B spent 150 tokens (22 s) thinking and had
#     not started the answer; with thinking off it answered 391 at once. Pass -rea on to turn it back on.
# Heat: a background loop checks CPU_Speed_Limit every 10 s and prints a warning below 100 (it does not stop).
# Usage: sh run.sh <path to llama-cli> <model GGUF> [arguments for llama-cli...]
set -eu
cli=$1
model=$2
shift 2
th=$(/usr/sbin/sysctl -n hw.logicalcpu)
(
  while :; do
    s=$(/usr/bin/pmset -g therm | /usr/bin/awk '/CPU_Speed_Limit/ {print $3 + 0}')
    if [ -n "$s" ] && [ "$s" -lt 100 ]; then
      echo "[aibox] The CPU is held to ${s} % of its speed by heat. It recovers after a short wait." >&2
    fi
    sleep 10
  done
) &
watch=$!
trap 'kill "$watch"' EXIT
"$cli" -m "$model" -t "$th" -fa off -c 8192 --reasoning off "$@"
