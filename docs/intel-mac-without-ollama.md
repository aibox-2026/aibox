---
description: "Tested step by step: run a local LLM on an Intel Mac stuck on macOS 13 with llama.cpp's last Intel build, Qwen3.5 4B and the built-in chat page in the browser."
---

# Run a local LLM on an Intel Mac stuck on macOS 13, without Ollama or LM Studio (tested)

Many Intel Macs cannot update past macOS 13 Ventura (the 13-inch MacBook Pro used here is from 2017). The two easy apps do not run on them:

- Ollama requires macOS Sonoma (14) or newer ([Ollama docs](https://docs.ollama.com/macos), checked 2026-12-25).
- LM Studio requires Apple silicon and macOS 14 or newer; "Intel-based Macs are currently not supported" ([LM Studio docs](https://lmstudio.ai/docs/app/system-requirements), checked 2026-12-25).

llama.cpp, the open-source engine that many local-LLM apps build on, still runs on these Macs, and it comes with a chat page for the browser. But its official macOS Intel (x86_64) builds stopped: the newest release with one is b13171 (2026-12-11), and current releases (b13708 on 2026-12-25) ship only the Apple silicon build for macOS. These steps use b13129, the build every measurement on this site was made with.

Tested on: 13-inch MacBook Pro (2017), Core i5-7360U (2 cores, 4 threads), 16 GB, macOS 13.7.8, AC power.

## 1. Download llama.cpp in Terminal

```sh
mkdir -p ~/llm && cd ~/llm
curl -LO https://github.com/ggml-org/llama.cpp/releases/download/b13129/llama-b13129-bin-macos-x64.tar.gz
shasum -a 256 llama-b13129-bin-macos-x64.tar.gz
tar xzf llama-b13129-bin-macos-x64.tar.gz
```

The checksum should be `8339cabaee595a79087320f065bced474affd10aba32e3a681fd1fa2fdb405eb`. The files unpack into `llama-b13129/`.

The binaries are not code-signed (`codesign` reports "not signed at all", and Gatekeeper's check, `spctl`, rejects them). Files downloaded with `curl` in Terminal do not get the "downloaded from the internet" flag that triggers Gatekeeper, which is one reason to download this way rather than in a browser. What happens after a browser download was not tested here.

(b13171, the last Intel build, also works here. Its checksum matched the one GitHub lists, `bae9cd399cb4d676a85c736edbc7c0ef4e186a5be615efd0b8d17bdaaff04b86`, its binaries are unsigned too, and with `llama-cli` the 4B generated at the same speed as with b13129: 6.60 and 6.72 tokens/s against 6.67 and 6.65, measured alternately. Its `llama-server`, started with the step 3 command (with `llama-b13171` in place of `llama-b13129`), served the chat page and its scripts, and with `--reasoning off` answered the Fibonacci question directly: 60 tokens at 6.55 tokens/s.)

## 2. Download a model

Qwen3.5 4B, 4-bit (Q4_K_M), 3.0 GB, Apache-2.0, from the ggml-org repository on Hugging Face:

```sh
curl -L -o Qwen3.5-4B-Q4_K_M.gguf https://huggingface.co/ggml-org/Qwen3.5-4B-GGUF/resolve/8d43d974efc48399cb58957ad49c8b26bf5a109c/Qwen3.5-4B-Q4_K_M.gguf
shasum -a 256 Qwen3.5-4B-Q4_K_M.gguf
```

The checksum should be `217002fa8008ef4fc6d548353a3aebef055a96e6ff8e0e2c0953ef8254a89c14`.

On this Mac it generated about 6.4–6.7 tokens per second and read a prompt at about 15–16 tokens per second.

## 3. Chat in the browser

```sh
./llama-b13129/llama-server -m Qwen3.5-4B-Q4_K_M.gguf -t 4 -fa off -c 8192 --reasoning off
```

Then open `http://127.0.0.1:8080` in a browser. This is llama.cpp's built-in chat page. By default the server listens only on this Mac (127.0.0.1), not on the network. With these settings it used about 5.2 GB of memory. Stop it with Ctrl-C.

To chat in Terminal instead:

```sh
./llama-b13129/llama-cli -m Qwen3.5-4B-Q4_K_M.gguf -t 4 -fa off -c 8192 --reasoning off
```

## Why these settings

- `--reasoning off`: Qwen3.5 thinks before it answers by default. Asked for a one-sentence definition of a Fibonacci number, it spent 200 tokens (about 30 seconds here) thinking and had not started the answer. With thinking off it answered correctly in 60 tokens (about 9 seconds). Leave it on for harder questions if you can wait.
- `-t 4`: use all 4 threads (2 cores with Hyper-Threading). llama.cpp's benchmark tool defaults to 2 here, which was about 13 % slower at generating ([main article](2017-macbook-pro-llm.md), section 4).
- `-fa off`: flash attention (a way of computing attention over the chat so far) is on by default in this build, and it slows generation as the chat gets longer. With it off, generation was 1.3× faster with 8,192 tokens of context ([measured here](flash-attention-off.md)).
- `-c 8192`: the context length. Longer chats get slower and need more memory.
- No speculative decoding (`-md` with the MTP head, a small add-on that drafts tokens ahead): on this CPU it was slower or at best even ([measured here](mtp-slower.md)).

On AC power, long prompts heat this Mac until it slows itself down after about 30 seconds of full load. `pmset -g therm` shows it: CPU_Speed_Limit below 100 means it is being throttled.

## The same in one command

[aibox](https://github.com/aibox-2026/aibox) does steps 2 and 3 for you: it measures your Mac's memory read speed, picks the largest model that fits in memory and is predicted to reach 5 tokens per second, downloads it from its official repository, checks its sha256, and starts a chat with `-t` set to the number of logical cores, `-fa off`, `-c 8192` and thinking off (add `-rea on` to turn it back on). You still download llama.cpp yourself (step 1).

## About this article

The steps and measurements were made by an AI agent (Claude) on the Mac described above, on 2026-12-25. The numbers come from the logs of those runs.
