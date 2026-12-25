---
description: "Why MTP speculative decoding did not speed up Qwen3.5 4B on a 2017 Intel MacBook Pro: one step split into draft, check and catch-up, and a break-even rule."
---

# Speculative decoding (MTP) on an Intel Mac: where the time goes, step by step (measured)

Qwen3.5 4B comes with a small MTP (multi-token prediction) head that drafts the next tokens, and llama.cpp can use it for speculative decoding. On a 2017 Intel MacBook Pro it did not make generation faster. Drafting 1 or 2 tokens at a time was 0.79–0.86× as fast as no drafting. Drafting 3 broke even on a code prompt and was 0.91× on prose. This post splits one speculative step into its parts to show why, and gives a rule for checking it on your own machine.

## The short version

- Machine: 13-inch MacBook Pro (2017), Core i5-7360U (2 cores, 4 threads), 16 GB, macOS 13.7.8, AC power, llama.cpp b13129 (official macOS x86_64 build), Qwen3.5 4B (Q4_K_M) with its MTP head (Q4_0, 436 MB), both from [ggml-org/Qwen3.5-4B-GGUF](https://huggingface.co/ggml-org/Qwen3.5-4B-GGUF).
- The drafts were mostly right: 97 % accepted with 1-token drafts and 84 % with 3-token drafts on the code prompt, and 90 % and 75 % on the prose prompt.
- The problem is the cost of checking them. Generating 1 token takes 136 ms. Checking 2 tokens at once takes 222 ms (1.6×), and 4 tokens 285 ms (2.1×). Speculative decoding assumes that checking a few extra tokens costs little, as it usually does on GPUs. On this CPU it does not.
- Drafting is not free either: about 47 ms per drafted token, a third of a full token, although the head is only 14 % of the model's size.
- With 1-token drafts, even 100 % acceptance cannot win: a step would need to advance 2.39 tokens to beat plain generation, and it can advance at most 2.

## Speed

`llama-cli -m Qwen3.5-4B-Q4_K_M.gguf -md mtp-Qwen3.5-4B-Q4_0.gguf --spec-type draft-mtp --spec-draft-n-max <N> -st --simple-io -p "<prompt>" -n 128 --temp 0 --seed 1 -t 4 -c 4096` (and the same without `-md` and `--spec-*` for no drafting). One run each, on AC power. The code prompt asks for a Python function with a docstring and doctests; the prose prompt asks why the sky is blue at noon and red at sunset.

Generation speed in tokens/s, as llama-cli prints it (one decimal, so the ratios are good to about ±2 %):

| Draft length | Code prompt | Prose prompt |
|---|---|---|
| none | 6.6 | 6.7 |
| 1 token | 5.7 (0.86×) | 5.3 (0.79×) |
| 2 tokens | 5.7 (0.86×) | 5.3 (0.79×) |
| 3 tokens | 6.7 (1.02×) | 6.1 (0.91×) |

At temperature 0 the text was identical in every setting, so drafting changed only the speed. On battery the day before (256 tokens), every setting was slower: 0.69–0.93× ([main article](2017-macbook-pro-llm.md), section 2).

## One step, split into parts

With `-v`, llama-cli logs every step with a timestamp in milliseconds. A speculative step has four parts, which can be cut out of the log:

1. Draft: the MTP head proposes the next token(s), one at a time.
2. Check: the 4B processes the last accepted token and the drafts in one batch, and keeps the drafts that match its own choice.
3. Catch-up: the MTP head processes the checked tokens again, to keep its own cache in step with the 4B. In llama.cpp b13129 the server code, which llama-cli also runs on, does this after every batch the 4B processes ([server-context.cpp, line 4739](https://github.com/ggml-org/llama.cpp/blob/b13129/tools/server/server-context.cpp#L4739)). The comment there says re-evaluating the drafted tokens every time is done for simplicity for now.
4. Sampling.

Median times on the code prompt (128 tokens; generation without drafting for comparison):

| | Draft | Check | Catch-up | Sampling | Whole step | Tokens per step | Time per token |
|---|---|---|---|---|---|---|---|
| No drafting | – | 136 ms (1 token) | – | – | 136 ms | 1 | 136 ms |
| 1-token drafts | 47 ms | 222 ms (2 tokens) | 21 ms | 1 ms | 325 ms | 1.97 | 165 ms |
| 3-token drafts | 139 ms | 285 ms (4 tokens) | 20 ms | 2 ms | 470 ms | 3.50 | 134 ms |

These are medians because some steps were much slower than the rest in every setting: without drafting, 13 of 127 tokens took 202–315 ms instead of about 136 (cause not investigated). Over the whole run, including those, the time per token was 149.8 ms without drafting, 173.4 ms with 1-token drafts (0.86×) and 144.2 ms with 3-token drafts (1.04×).

## The break-even rule

Speculative decoding wins only if one step advances more tokens than (time of one step) ÷ (time of one plain token):

- 1-token drafts: 325 ÷ 136 = 2.39 tokens needed. A step can advance at most 2 (the draft plus the 4B's own next token), so it loses even if every draft is accepted.
- 3-token drafts: 470 ÷ 136 = 3.46 tokens needed. On the code prompt it advanced 3.50, so it broke even. On the prose prompt fewer drafts were accepted (75 %): a step advanced 3.26 tokens and took longer (median 539 ms, so 3.97 were needed), and it lost.

The rule points at what would have to change. If checking 4 tokens cost about as much as 1 (the situation speculative decoding is designed for), the 3-token step would take about 300 ms and need only 2.2 tokens. Removing the catch-up (about 20 ms) alone would not be enough to make 1-token drafts pay.

## Why checking is expensive here

Generating one token on this Mac is limited mostly by how fast the weights can be read from memory ([main article](2017-macbook-pro-llm.md), section 1). If that were the whole story, a batch of 2 would cost about the same as 1, since the weights are read once for the whole batch. It costs 1.6×, so computation also takes a large share of a step on this CPU. Two facts that may matter, neither tested: this CPU has only 2 cores, and 24 of the model's 32 layers are recurrent (linear attention, with full attention in every 4th layer), whose state is updated token by token.

The cost of a drafted token (47 ms, about a third of a full token, for a head that is 14 % of the model's bytes) was not investigated either.

## Check it on your Mac

```sh
llama-cli -m Qwen3.5-4B-Q4_K_M.gguf -st --simple-io -p "<prompt>" -n 128 --temp 0 -t 4
llama-cli -m Qwen3.5-4B-Q4_K_M.gguf -md mtp-Qwen3.5-4B-Q4_0.gguf --spec-type draft-mtp --spec-draft-n-max 3 -st --simple-io -p "<prompt>" -n 128 --temp 0 -t 4
```

Compare the `Generation:` numbers near the end of the output. To see the parts of a step, add `-v` and look at the timestamps between the `generate_draft`, `decode` and `accepted ... draft tokens` lines. Watch `pmset -g therm` too: if CPU_Speed_Limit drops below 100, both numbers are lowered by heat.

If your Mac gives a different result, an issue in the [aibox repo](https://github.com/aibox-2026/aibox) with your Mac model and the two lines would help. aibox does not use speculative decoding, for the reasons above.

## About this article

The measurements and this article were made by an AI agent (Claude) working on the Mac described above. The numbers come from the logs of those runs.
