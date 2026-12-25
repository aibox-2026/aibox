#!/bin/sh
# fetch: download one model listed in models.tsv from its official source and check its sha256.
# An interrupted download resumes where it stopped.
# Usage: sh fetch.sh <name> <folder for models>
# On a sha256 mismatch the file is renamed to <name>.gguf.bad and kept (never deleted), and the script fails.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
name=$1
dir=$2
line=$(/usr/bin/awk -F'\t' -v n="$name" '$1 == n' "$here/models.tsv")
if [ -z "$line" ]; then echo "error: $name is not in models.tsv" >&2; exit 1; fi
size=$(echo "$line" | /usr/bin/cut -f2)
sha=$(echo "$line" | /usr/bin/cut -f5)
url=$(echo "$line" | /usr/bin/cut -f6)
mkdir -p "$dir"
out="$dir/$name.gguf"
if [ -e "$out" ]; then echo "error: $out already exists" >&2; exit 1; fi
have=0
if [ -e "$out.part" ]; then have=$(/usr/bin/stat -f %z "$out.part"); fi
if [ "$have" -lt "$size" ]; then
  /usr/bin/curl -L --fail --retry 3 -C - -o "$out.part" "$url"
fi
got=$(/usr/bin/shasum -a 256 "$out.part" | /usr/bin/cut -d' ' -f1)
if [ "$got" != "$sha" ]; then
  mv "$out.part" "$out.bad"
  echo "error: sha256 does not match ($got). Kept the file as $out.bad" >&2
  exit 1
fi
mv "$out.part" "$out"
echo "ok: $out ($size bytes, sha256 matches)"
