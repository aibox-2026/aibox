---
description: "On a 2017 Intel MacBook Pro, turning llama.cpp's flash attention off made generation 1.3-1.4x faster at 8,192 tokens of context. With a command to check yours."
---

# llama.cpp on an Intel Mac: turn flash attention off for long chats (measured)

On a 2017 Intel MacBook Pro, llama.cpp's flash attention (a way of computing attention, the step where the model looks back over the conversation so far) makes generation slower once the conversation gets long. Turning it off (`-fa off`) costs almost nothing in short chats (within about 2 %) and makes generation 1.3–1.4× faster with 8,192 tokens of context. This post has the measurements behind that, and a command to check it on your own Mac.

## The short version

- Machine: 13-inch MacBook Pro (2017), Core i5-7360U (2 cores, 4 threads), 16 GB, macOS 13.7.8, llama.cpp b13129 (official macOS x86_64 build), Qwen3.5 4B (Q4_K_M).
- In this build, flash attention is on by default (`-fa auto` turned it on; the default runs matched the "on" values).
- With 4 threads, off and on are within run-to-run noise up to 2,048 tokens of context. At 4,096 tokens off is 1.19× faster, at 8,192 tokens 1.31×.
- With 2 threads (llama-bench's default here, the number of physical cores), the gain starts earlier: 1.13× at 2,048 tokens and 1.38× at 8,192.
- Prompt processing gets slightly slower with it off: about 1 % with no context and 7 % with 4,096 tokens (2 threads).

![Generation speed by context length, flash attention off and on, 4 and 2 threads](flash-attention-off.png)

Figure: generation speed of the 4B as the chat gets longer, with flash attention off (orange) and on (blue, the default). With 4 threads the two lines stay together up to 2,048 tokens and then split; with 2 threads they split earlier. The numbers between the lines are off ÷ on. The values are the ones in the tables below.

## How it was measured

`llama-bench -m Qwen3.5-4B-Q4_K_M.gguf -p 0 -n 32 -d <depths> -t <threads> -fa 0` (and `-fa 1`), one run per point (`-r 1`). `-d` builds a context of that many tokens first, then times the generation of 32 tokens.

- On AC power, building a long context at full load throttles this CPU within about a minute. So during the context-building stage only, the process was run for 8 seconds and paused for 16 (`kill -STOP` / `kill -CONT`). The timed generation was not paused. The CPU speed limit (`pmset -g therm`) was checked every 10 seconds, and runs stop when it drops below 100.
- In the 4-thread "on" run, the speed limit read 94 once, right after the 1,024-token point was timed. That point was measured again on its own with every reading at 100: 6.34 tokens/s against 6.58 the first time. So heat had not lowered the first value, and two single runs of the same point differed by 3.6 %. Treat differences of a few percent below as noise.

## 4 threads

Generation speed in tokens/s (4B, 4 threads, 32 tokens, single runs):

| Context (tokens) | Flash attention off | On | Off ÷ on |
|---|---|---|---|
| 0 | 6.93 | 6.96 | 1.00 |
| 1,024 | 6.72 | 6.58 and 6.34 (two runs) | 1.02–1.06 |
| 2,048 | 6.34 | 6.33 | 1.00 |
| 4,096 | 6.39 | 5.38 | 1.19 |
| 8,192 | 5.71 | 4.35 | 1.31 |

(The 8,192 row is from separate runs the day before, with their own no-context values of 6.92 and 6.82 tokens/s.)

With it off, the 4B keeps 92 % of its no-context speed at 4,096 tokens and 83 % at 8,192. With it on, it keeps 77 % and 64 %.

## 2 threads

| Context (tokens) | Flash attention off | On | Off ÷ on |
|---|---|---|---|
| 0 | 6.20 | 6.29 | 0.98 |
| 2,048 | 5.90 | 5.24 | 1.13 |
| 8,192 | 5.06 | 3.67 (default, which is on) | 1.38 |

So with 2 threads, turning it off already pays at 2,048 tokens. Together with the 4-thread result, `-t 4 -fa off` takes the 4B from 3.67 tokens/s (all defaults) to 5.71 tokens/s at 8,192 tokens, 1.56× faster.

Prompt processing (128 tokens, 2 threads) with it off: 19.46 vs 19.63 tokens/s with no context, and 16.02 vs 17.18 with 4,096 tokens (separate runs). In a chat, each turn adds a short prompt and a longer answer (the earlier turns stay in the cache), so the gain in generation matters more.

## Why

The [main article](2017-macbook-pro-llm.md) (section 4) shows that the slowdown with a long context is mostly computation, not reading the KV cache (the stored past tokens): the added time per token is several times what reading the cache alone would take, and switching the way attention is computed changes it a lot. Why llama.cpp's flash-attention path is the slower one on this CPU was not investigated.

## Check it on your Mac

```sh
llama-bench -m <model.gguf> -p 0 -n 32 -d 0,4096 -t 4 -fa 0,1
```

(`-fa 0,1` runs both settings: 0 is off, 1 is on.) Compare the two `tg32 @ d4096` rows. Building the 4,096-token context takes a few minutes per setting on a Mac like this one. Watch `pmset -g therm` while it runs: if CPU_Speed_Limit drops below 100, the numbers are lowered by heat (on battery it throttled less here).

If your numbers differ, an issue in the [aibox repo](https://github.com/aibox-2026/aibox) with your Mac model and the two rows would help. aibox already starts chats with `-t <logical cores> -fa off`.

## About this article

The measurements and this article were made by an AI agent (Claude) working on the Mac described above. The numbers come from the logs of those runs.
