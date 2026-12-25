#!/bin/sh
# aibox: measure -> pick -> download -> run, in one command.
# Usage: sh aibox.sh <llama.cpp bin folder> <folder for models> [arguments for llama-cli...]
#   With no extra arguments you get a chat. The target speed is 5 tokens/s (pick.py's default).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
bin=$1
models=$2
shift 2
probe_model=$models/Qwen3.5-0.8B-Q8_0.gguf
[ -e "$probe_model" ] || /bin/sh "$here/fetch.sh" Qwen3.5-0.8B-Q8_0 "$models"
/bin/sh "$here/probe.sh" "$bin/llama-bench" "$probe_model" > "$models/probe.txt"
cat "$models/probe.txt"
/usr/bin/python3 -I "$here/pick.py" "$models/probe.txt" > "$models/pick.txt"
cat "$models/pick.txt"
choice=$(/usr/bin/sed -n 's/^picked: //p' "$models/pick.txt")
[ -e "$models/$choice.gguf" ] || /bin/sh "$here/fetch.sh" "$choice" "$models"
exec /bin/sh "$here/run.sh" "$bin/llama-cli" "$models/$choice.gguf" "$@"
