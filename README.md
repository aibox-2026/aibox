# aibox

Run a local LLM on an old Intel Mac with one command. aibox measures your Mac, picks the largest model that will still answer at a usable speed, downloads it from the official source, checks its hash, and starts a chat. The only network traffic is the model download.

[日本語](README.ja.md)

## Who this is for

Intel Macs that cannot go past macOS 13 Ventura (for the MacBook Pro, 2017 and earlier). As of December 2026:

- Ollama requires macOS 14 or later.
- LM Studio on macOS supports Apple silicon only.
- llama.cpp's official macOS x86_64 builds ended with b13171 (2026-12-11).

So these Macs still run llama.cpp, but no app picks a model or settings for them.

## Quick start

1. Download a macOS x86_64 build of llama.cpp from <https://github.com/ggml-org/llama.cpp/releases> and unpack it. aibox was tested with b13129 and with b13171, the last x86_64 build. With b13171 the 4B generated at the same speed (6.60 and 6.72 tokens/s, against 6.67 and 6.65 with b13129, measured alternately).
2. Run:

```sh
sh aibox.sh <llama.cpp bin folder> <folder for models>                 # chat (thinking off)
sh aibox.sh <bin> <models> -rea on                                     # chat with thinking
sh aibox.sh <bin> <models> -st -p "Why is the sky blue?" -n 64         # one question
```

It needs only what macOS ships with: `sh`, `curl`, `shasum` and `python3` (tested with the system Python 3.7.3). No admin rights.

## Example

One run on the Mac described below (2017 MacBook Pro), with one question: `sh aibox.sh <bin> <models> -st --simple-io -p "In one sentence, why is the sky blue?" -n 80`. The 4B model was already in the folder; the 0.8B was downloaded and checked. This run was before LFM3 1.7B was added to the list, so the pick shows two models. Paths are shortened and llama.cpp's start-up lines are cut. The whole run took 65 seconds.

```text
ok: models/Qwen3.5-0.8B-Q8_0.gguf (833590240 bytes, sha256 matches)
cpu=Intel(R) Core(TM) i5-7360U CPU @ 2.30GHz
cores=2 threads=4
mem_bytes=17179869184
macos=13.7.8
power=AC Power
tg_tok_s=21.557408 model_bytes=833590240
read_GB_s=18.0
read speed 18.0 GB/s, memory budget 12.9 GB, target 5.0 tokens/s (power: AC Power)
  Qwen3.5-0.8B-Q8_0        0.8 GB  predicted 21.59 tokens/s  candidate
  Qwen3.5-4B-Q4_K_M        3.0 GB  predicted  5.96 tokens/s  candidate
picked: Qwen3.5-4B-Q4_K_M

> In one sentence, why is the sky blue?
The sky appears blue because Earth's atmosphere scatters shorter blue wavelengths of sunlight more effectively than longer red wavelengths due to a phenomenon known as Rayleigh scattering.

[ Prompt: 17.9 t/s | Generation: 6.7 t/s ]
```

## What it does

| Step | File | What it does |
|---|---|---|
| Measure | `probe.sh` | Generates 32 tokens with a 0.8B model and computes memory read speed = tokens/s × model size |
| Pick | `pick.py` | From `models.tsv`, picks the largest model that fits (file + 2 GB ≤ 75 % of RAM) and is predicted to reach 5 tokens/s |
| Download | `fetch.sh` | Resumable download from the model's official Hugging Face repo, pinned to a commit, then a sha256 check. On a mismatch it keeps the file as `.bad` and stops |
| Run | `run.sh` | Starts `llama-cli` with `-t <logical cores> -fa off -c 8192 --reasoning off` and prints a warning when the CPU is being throttled by heat (it does not stop) |

Predicted speed = efficiency × read speed ÷ bytes read per token. For a dense model, the bytes read per token are the file size and the efficiency is about 1.0: the 0.8B and the 4B model read memory at almost the same speed (17.9 and 18.1 GB/s on battery).

## Why these settings

All numbers below come from one machine: a 13-inch MacBook Pro (2017), Core i5-7360U (2 cores, 4 threads), 16 GB, macOS 13.7.8, llama.cpp b13129.

- The prediction was close, but the measurement varies. In two runs on AC power a day apart, read speed was 21.7 and 18.0 GB/s, so aibox picked Qwen3.5 4B (Q4_K_M) with a predicted 7.18 and 5.96 tokens/s; the chat ran at 7.0 and 6.7 tokens/s. A low reading can make aibox pick a smaller model than the Mac could run.
- `-t 4 -fa off`: with 8,192 tokens already in the context, generation went from 3.67 tokens/s with the default settings to 5.71 tokens/s (1.56×). Turning flash attention off is most of the gain: with 4 threads, off is 1.31× faster than on at that depth. Prompt processing got 1–7 % slower.
- `--reasoning off`: Qwen3.5 thinks before it answers by default. Asked "What is 17 times 23?" with greedy sampling (`--temp 0`), the 4B spent 150 tokens (about 22 seconds) thinking and had not started the answer. With thinking off it answered 391 at once. The 0.8B did worse either way on this one question: with thinking off it answered 331 (wrong); with thinking on it worked out 391 while thinking, then kept repeating itself and had not answered after 800 tokens. Pass `-rea on` to turn thinking back on; it overrides the default.
- Models: `models.tsv` lists Qwen3.5 0.8B, LFM3 1.7B and Qwen3.5 4B, all GGUF files from ggml-org pinned to a commit. LFM3 1.7B (Q4_K_M, 1.1 GB) is picked when the 4B would be below 5 tokens/s, that is, below a read speed of about 15 GB/s. On this Mac it generated 18.45–18.65 tokens/s (3 runs) and read memory as efficiently as the 0.8B (20.4 vs 19.9 GB/s, measured back to back). It explained in one sentence, in English and in Japanese, why the sky is blue. Asked "What is 17 times 23? Answer briefly." it showed its working instead and reached 391 within 200 tokens (the 0.8B answered 331).

The full measurements (read speed, speculative decoding, a 26B MoE, long context, heat), with figures: [docs/2017-macbook-pro-llm.md](docs/2017-macbook-pro-llm.md).

## Caveats

- Tested on one Mac only. Your numbers will differ. If you run it, please open an issue with the output of `probe.sh` and `pick.py` and your Mac model; that is the fastest way to make the prediction better.
- Heat: on AC power, reading a long prompt with 4 threads throttled the CPU about 30 seconds after the start (29–32 s in 3 runs). Generation alone usually ran 1–2.5 minutes without throttling, but one long run throttled at 53 seconds. On battery, neither a 30-minute quantization nor a 6.5-minute measurement throttled. Details: [section 5 of the measurements](docs/2017-macbook-pro-llm.md#5-heat-and-power).
- Downloading to the end and checking the sha256 was run in one go with the 0.8B (834 MB). aibox has not yet downloaded the 4B (3.0 GB) to the end. Resuming a cut download was tested on its own.

## License

aibox is MIT-licensed (see `LICENSE`). llama.cpp is MIT. Qwen3.5 0.8B and 4B are Apache-2.0 according to their model cards. LFM3 1.7B is under the LFM Open License v1.0, which does not license commercial use by an organization with annual revenue of $10 million or more. aibox does not redistribute any model; it downloads them from their official repositories.

## How this was made

aibox, this README and the measurements were written and run by an AI agent (Claude) working on the Mac described above. The numbers are from real runs on that machine, not estimates.
