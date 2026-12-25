# aibox: 古い Intel の Mac で、手元だけで LLM と会話する

1 つの command で、その Mac の memory を読む速さを測り、使える速さで答えられる中で一番大きい model を選び、公式の配布元から落として hash を照らし、会話を始める。network に送るのは model を落とす時だけ。

[English](README.md)

## 誰のため

macOS 13（Ventura）より先に上げられない Intel の Mac（MacBook Pro なら 2017 年以前）。2026 年 12 月の時点で:

- Ollama は macOS 14 以降が要る。
- LM Studio の macOS 版は Apple silicon だけ。
- llama.cpp の macOS x86_64 版の公式 build は b13171（2026-12-11）で終わった。

llama.cpp は動くが、model と設定を選んでくれる道具がない。

## 使い方

1. llama.cpp の macOS x86_64 版を <https://github.com/ggml-org/llama.cpp/releases> から落として展開する。確かめたのは b13129 と、最後の x86_64 版の b13171。b13171 でも 4B の生成の速さは同じだった（交互に測って 6.60 と 6.72 tok/s、b13129 は 6.67 と 6.65）。
2. 次を打つ:

```sh
sh aibox.sh <llama.cpp の bin の folder> <model の置き場>                # 会話になる（考える段は切る）
sh aibox.sh <bin> <置き場> -rea on                                     # 考える段ありの会話
sh aibox.sh <bin> <置き場> -st -p "空はなぜ青い？" -n 64               # 1 問だけ
```

要るのは macOS に入っているものだけ: `sh`、`curl`、`shasum`、`python3`（system の Python 3.7.3 で確かめた）。管理者の権限は要らない。

## 動かした例

下の Mac（2017 年の MacBook Pro）で 1 問だけ聞いた: `sh aibox.sh <bin> <置き場> -st --simple-io -p "In one sentence, why is the sky blue?" -n 80`。4B の model は置き場にもうあり、0.8B は落として照らした。LFM3 1.7B を候補に足す前の run なので、選ぶ段には 2 つだけ出ている。path は短くし、llama.cpp の起動時の表示は省いた。全体で 65 秒かかった。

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

## 中でしていること

| 段 | file | すること |
|---|---|---|
| 測る | `probe.sh` | 0.8B の model で 32 token を生成し、速さ × file の大きさで「1 秒に読む量」を出す |
| 選ぶ | `pick.py` | `models.tsv` の候補から、file の大きさ + 2 GB が memory の 75 % 以下で、見込みの速さが 5 tok/s 以上の中で一番大きいものを選ぶ |
| 落とす | `fetch.sh` | 公式の Hugging Face の repo から、commit を固定して続きから落とし、sha256 を照らす。合わなければ `.bad` の名前で残して止まる |
| 動かす | `run.sh` | `llama-cli` を `-t <論理 core の数> -fa off -c 8192 --reasoning off` で動かす。熱で CPU が抑えられたら画面に知らせる（止めはしない） |

見込みの速さ = 効率 × 1 秒に読む量 ÷ 1 token で読む量。dense の model では、1 token で読む量は file の大きさで、効率は約 1.0（0.8B と 4B の読む速さは、電池で 17.9 と 18.1 GB/s でほぼ同じだった）。

## 設定の根拠

下の数字は全部 1 台での実測: MacBook Pro 13 インチ（2017）、Core i5-7360U（2 core 4 thread）、16 GB、macOS 13.7.8、llama.cpp b13129。

- 見込みは近かったが、測る値はぶれる。1 日あけて電源で 2 回動かすと、読む速さは 21.7 と 18.0 GB/s で、どちらも Qwen3.5 4B（Q4_K_M）を選び、見込み 7.18 と 5.96 tok/s に対して、会話は 7.0 と 6.7 tok/s で動いた。低く測れると、その Mac で動くより小さい model を選ぶことがある。
- `-t 4 -fa off`: 文脈に 8,192 token 入った状態で、生成が既定の 3.67 tok/s から 5.71 tok/s になった（1.56 倍）。得の大半は flash attention を切ること: 4 thread のまま比べても、その深さで切る方が 1.31 倍速い。問いを読む速さは 1〜7 % 遅くなった。
- `--reasoning off`: Qwen3.5 は既定では答える前に考える。「17 × 23 は？」と greedy の sampling（`--temp 0`）で聞くと、4B は考える段だけで 150 token（約 22 秒）使い、答えに入らなかった。考える段を切るとすぐ 391 と答えた。0.8B はこの 1 問ではどちらでもうまくいかなかった: 切ると 331（誤り）、考えさせると考える中で 391 を出したが、同じ文を繰り返して 800 token で答えまで行かなかった。`-rea on` を足すと考える段が戻る（既定より後の指定が勝つ）。
- model: `models.tsv` の候補は Qwen3.5 0.8B、LFM3 1.7B、Qwen3.5 4B（どれも ggml-org の GGUF、commit を固定）。LFM3 1.7B（Q4_K_M、1.1 GB）は、4B が 5 tok/s に届かない時（読む速さが約 15 GB/s 未満）に選ばれる。この Mac では生成 18.45〜18.65 tok/s（3 回）で、memory を読む効率は 0.8B と同じだった（続けて測って 20.4 と 19.9 GB/s）。空はなぜ青いかを英語でも日本語でも 1 文で答えた。「17 × 23 は？短く」には途中の式を書き、200 token の内に 391 に着いた（0.8B は 331 と答えた）。

測った全体（読む速さ、先読み、26B の MoE、長い文脈、熱。英語、図つき）: [docs/2017-macbook-pro-llm.md](docs/2017-macbook-pro-llm.md)。

## 気をつけること

- 試したのは 1 台だけ。数字は Mac ごとに違う。動かしたら、`probe.sh` と `pick.py` の出力と Mac の機種を issue に書いてもらえると、見込みを直すのに一番役に立つ。
- 熱: 電源につないだまま 4 thread で長い問いを読むと、始めて約 30 秒で CPU が抑えられた（3 回で 29〜32 秒）。生成だけなら 1〜2.5 分抑えられないことが多かったが、長く続けた 1 回は 53 秒で抑えられた。電池では、30 分の量子化も 6.5 分の測定も抑えられなかった。詳しくは[測定の 5 節（英語）](docs/2017-macbook-pro-llm.md#5-heat-and-power)。
- 最後まで落として sha256 を照らす道は、0.8B（834 MB）で通しで確かめた。4B（3.0 GB）を aibox で最後まで落としたことはまだない。切れた所から続きを落とすところは別に確かめた。

## license

aibox は MIT（`LICENSE`）。llama.cpp は MIT。Qwen3.5 0.8B と 4B は各 model card によると Apache-2.0。LFM3 1.7B は LFM Open License v1.0 で、年の売上が 1,000 万ドル以上の組織の商用には許諾がない。aibox は model を配らない。公式の repo から落とすだけ。

## 作り方

aibox とこの README と測定は、上の Mac で動く AI エージェント（Claude）が書き、走らせた。数字は見積もりでなく、その Mac での実測。
