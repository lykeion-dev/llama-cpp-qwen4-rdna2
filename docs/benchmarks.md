# ベンチマークの内容と結果（v1.5-rmkq4）

未改造の上流 llama.cpp（上流 `bca9a749` を同じ CMake 設定でビルド）と **v1.5-rmkq4** を、
同じモデル・同じ実行設定・同じ 1 台で比べた結果です。
**標準ベンチマーク（llama.cpp 標準ツール、他モデル・他環境とも比べやすい）** を先に、**参考: このプロジェクト固有の実用テスト（E2E）** を後に置きます。
詳細な生データ・手順・パッチは [標準ベンチマークのレポート](https://github.com/lykeion-dev/qwen4-llamacpp-tuning/blob/main/reports/standard-bench-20261226/REPORT.md) にあります。

## 1. 計測環境（両方共通）

| 項目 | 値 |
|---|---|
| マシン | Ryzen 7 7735HS（8 コア / 16 スレッド）、32 GB DDR5-4800（デュアルチャネル、理論帯域 76.8 GB/s） |
| GPU | AMD Radeon 680M（RADV REMBRANDT、GFX1033 = RDNA2、12 CU）。内蔵 GPU（APU）なので専用 VRAM は BIOS 設定で 0.5 GiB のみ、残りは GTT としてシステム RAM から借りる（**GTT 26 GiB**） |
| OS / ドライバ | EndeavourOS、Linux 7.3.9、Mesa 26.3.2（RADV）、Vulkan 1.4.363 |
| モデル（標準ベンチ） | Qwen4-35B-A3B **UD-IQ3_S**（参考: UD-IQ4_XS）。`--ple`・LoRA・MTP は使わず、モデル内蔵 PLE を CPU に置く。**フル精度 BF16（参考）**: `unsloth/Qwen4-35B-A3B-GGUF` の BF16 3 シャード（105.06 GiB）を CPU 実行（`-dev none -ngl 0`） |
| モデル（E2E・参考） | Qwen4-35B-A3B UD-IQ3_S ＋ Engram Q8_0 ＋ multilingual-fix LoRA ＋ MTP（`--spec-draft-n-max 2`） |
| 比較 | **未改造の上流 llama.cpp** vs **v1.5-rmkq4**（断りがない限りモデルは同じ UD-IQ3_S。どちらも `GGML_VK_DISABLE_INTEGER_DOT_PRODUCT=1` で計測） |
| 共通フラグ | `-dev Vulkan0 -ngl 999 -ot per_layer_token_embd=CPU -lm mmap -lzm on -fa on -ctk q8_0 -ctv q8_0` |
| v1.5 の env | `QWEN4_MOE_K_EXEC=10 QWEN4_MOE_K_NORM=10 QWEN4_MOE_MIN_LAYER=16 QWEN4_MOE_MAX_TOKENS=8`、`QWEN4_HYBRID_SUFFIX=1`、`QWEN4_VK_PREFILL_DRAIN_MODE=submit QWEN4_VK_PREFILL_DRAIN_MIN_BATCH=32`（本番 `.env` と同一） |

`GGML_VK_DISABLE_INTEGER_DOT_PRODUCT=1` は、GPU の整数ドット積命令（DP4A）を使う Vulkan カーネルを無効にする設定です。
Mesa 26.3.2 RADV の不具合（`mul_mat_vecq.comp` が未マップの GPU 仮想アドレスへアクセスして GPU がリセットされる）を避けるため、両方に付けています。
`llama-bench` / `llama-perplexity` は `-m` に対象モデルの GGUF を指定すれば同じ手順で他モデルも測れます（ハードウェアや量子化が違えば絶対値は変わります）。

## 2. 数字の読み方

- **トークン (token)**: モデルが文字列を分割した単位。英語なら単語の一部、日本語なら 1〜2 文字程度。**トークン/秒（tok/s）は大きいほど速い**。
- **prefill（プロンプト処理）**: 入力された文章をモデルに読ませて内部状態を作る処理。長い入力ではここが時間の大半を占める。入力トークン数 ÷ 秒で測る。
- **decode（生成）**: 出力を 1 トークンずつ（MTP があれば数トークンずつ）作る処理。出力トークン数 ÷ 秒で測る。
- **HellaSwag / acc_norm**: 状況説明に続く 4 つの文から最も自然なものを選ぶ多肢選択テスト。**acc_norm** は各選択肢の「長さ正規化した平均対数尤度」が最大の選択肢を選んだときの正答率（%）。高いほど良い。
- **MTP 採択率**（draft acceptance）: 投機で先読みした候補トークンのうち、検証で採用された割合（採用数 ÷ 先読み数）。
- その他の用語（GTT、DP4A、LoRA、Engram/PLE、GiB など）は「[7. 用語集](#7-用語集)」を参照。

## 3. 標準ベンチマーク 1: `llama-bench`（llama.cpp 標準の速度計測）

`llama-bench` は llama.cpp に付属する計測ツールで、サーバーやチャットテンプレートを通しません。
LoRA・外部 Engram（`--ple`）・MTP も使いません（モデル内蔵の PLE を CPU 側に置いて使用）。
**「llama.cpp 本体の処理速度がどれだけ変わったか」**を見るための数値です。

条件: `-m UD-IQ3_S shard1 -dev Vulkan0 -ngl 999 -ot per_layer_token_embd=CPU -lm mmap -lzm on -fa on -ctk q8_0 -ctv q8_0 -b 2048 -ub 2048 -p 512,2048 -n 32,128 -r 5`、`GGML_VK_DISABLE_INTEGER_DOT_PRODUCT=1`。
v1.5 には §1 表の `v1.5 の env` を付けています。`-lm` は `--load-mode`、`-lzm` は `--lazy-mode` の短縮形です。

| テスト | 何を測っているか | 未改造の上流（トークン/秒） | v1.5-rmkq4（トークン/秒） | 差 |
|---|---|---:|---:|---:|
| **pp512** | 512 トークンの入力を一気に処理（prefill）する速さ | 164.441 ± 1.529 | **234.520 ± 3.208** | **+42.62%** |
| **pp2048** | 2048 トークンの入力を一気に処理する速さ | 198.801 ± 0.994 | **274.988 ± 6.576** | **+38.32%** |
| **tg32** | 32 トークンを生成（decode）する速さ | 20.776 ± 0.072 | **20.935 ± 0.044** | **+0.76%** |
| **tg128** | 128 トークンを生成する速さ | 20.973 ± 0.038 | **21.166 ± 0.040** | **+0.92%** |

（± は 5 回の計測の標準偏差。実行順は 上流 → v1.5、30 秒冷却。前回 2026-12-23（pp512 と tg128 のみ計測）の
4 値 165.014 / 233.110 / 20.783 / 21.083 と ±1% 程度で一致しています。）

参考: より大きい量子化 **UD-IQ4_XS** では、pp512 169.788 → **242.304**（+42.71%）、pp2048 206.000 → **278.237**（+35.07%）、
tg32 19.728 → 19.761（+0.17%）、tg128 19.917 → 19.965（+0.24%）でした。

**pp512 が +42% も速くなった理由**: 同じ v1.5 のバイナリで環境変数だけ切り替えて 3 回計測（`-r 3`）すると、
prefill の drain（`QWEN4_VK_PREFILL_DRAIN_MODE=submit`）を外したとき 165.2、付けたとき 235.5 トークン/秒になりました。
つまりこの差はほぼ **prefill drain の効果**です。

**tg128 の内訳**（2026-12-23 のアブレーション）: `rm_kq=4` の効果 +4.1%（20.78 → 21.64。drain なし・K10 なしの v1.5）を、
MoE の K10 化（21.64 → 21.15、約 −2.3%）がほぼ打ち消し、本番フル env では 21.08（上流比 +1.4%）でした。今回は 20.97 → 21.17（+0.9%）を実測しています。

## 4. 参考: フル精度 BF16 の `llama-bench`（CPU）と Qwen 公式公称ベンチマーク

### 4-1. フル精度 BF16 の `llama-bench`（未改造の上流、CPU 実行）

フル精度 BF16 モデル（`unsloth/Qwen4-35B-A3B-GGUF` の BF16 3 シャード、112,810,988,000 B = 105.06 GiB）は
GPU の GTT 26 GiB に載らないため、CPU/NVMe 実行（`-dev none -ngl 0 -t 16 -b 2048 -ub 2048`）で `llama-bench` を 1 回ずつ計測しました。

| テスト | フル精度 BF16（CPU 実行、1 回・`--no-warmup`） | 参考: 未改造の上流 / UD-IQ3_S（GPU） |
|---|---:|---:|
| pp512 | 7.11 トークン/秒 | 164.4 トークン/秒 |
| pp2048 | 20.08 トークン/秒 | 198.8 トークン/秒 |

- 実行条件がまったく違う（CPU/NVMe vs GPU/GTT）ため、**BF16 の値は UD-IQ3_S の GPU 値と比較できません**。
- `tg`（生成）は CPU では 1 トークンごとのモデル読み直しになり非現実的なため未計測です。
- 生データ・コマンド・検証は [フル精度 BF16 のレポート](https://github.com/lykeion-dev/qwen4-llamacpp-tuning/blob/main/reports/fullprec-bench-20261226/REPORT.md) を参照。

### 4-2. Qwen4-35B-A3B の公称ベンチマーク（Qwen 公式公表値、当方未再計測）

Qwen 公式モデルカード（`Qwen/Qwen4-35B-A3B` の Benchmark Results チャート）に掲載された Qwen4-35B-A3B の公表値です。
当方の llama.cpp / UD-IQ3_S 構成で測った値ではなく、Qwen 自身の評価環境・設定での結果であり、当方の量子化・改造版の数値とは直接比較できません。

| ベンチマーク | 内容 | Qwen4-35B-A3B 公称値 |
|---|---|---:|
| DeepSWE v1.1 | ソフトウェアエンジニアリング | 61.8 |
| Terminal Bench 4.1 | ターミナルエージェント | 21.2 |
| FrontierCode-AA 2.0 | 高難度ソフトウェアエンジニアリング | 16.1 |
| NL2Repo | リポジトリ開発 | 51.7 |
| Work360 | 実務・専門業務（Qwen 社内ベンチ） | 42.9 |
| APEX Agents v1.1 | エージェント業務 | 59.0 |
| AA-Briefcase v1.1 (Elo) | 専門業務 | 1486 |
| AutomationBench-AA | タスク自動化 | 57.9 |
| HealthBench Professional | 医療・ヘルスケア推論 | 47.4 |
| GPQA | 大学院レベルの推論 | 86.9 |
| Chartography | チャート理解 | 27.8 |
| VideoIndex | 映像理解 | 52.9 |

- 出典: [Qwen/Qwen4-35B-A3B モデルカード](https://huggingface.co/Qwen/Qwen4-35B-A3B) の Benchmark Results（公式チャート）。数値は同チャートを転記した
  [glm5.app の整理記事（2026-12-05 確認）](https://glm5.app/blog/qwen-4-35b-benchmarks) に基づきます。公式チャート画像そのものの再 OCR・原典照合は行っていないため、引用時は原典も確認してください。
- Qwen の注記: Terminal Bench 4.1 / FrontierCode-AA 2.0 / AA-Briefcase v1.1 / AutomationBench-AA は Artificial Analysis のスコアを引用、
  APEX Agents v1.1 は Mercor leaderboard のスコアを引用、Work360 は Qwen 社内ベンチマークです。

## 5. 標準ベンチマーク 3: HellaSwag（4 択の常識推論、400 問）

HellaSwag は、短い状況説明に続く 4 つの文から最も自然なものを選ぶ多肢選択ベンチマークです（検証セット 10,042 問）。
llama.cpp の `llama-perplexity --hellaswag` は各選択肢の「長さ正規化した平均対数尤度」が最大のものを正解とする **acc_norm**（%）を計算します。
llama.cpp の既定どおり、全 10,042 問からランダムに 400 問を選んで採点しました（データは `scripts/get-hellaswag.sh` と同じ配布元の `hellaswag_val_full.txt`、7,770,677 B）。

**注意（llama.cpp 標準コマンドが Qwen4 で動かない点）**: 標準の `--hellaswag` は 4 つの選択肢の共通プレフィックスを
1 回だけ計算して 4 シーケンスで共有しますが、Qwen4 の PLE（Engram）は 1 つのトークンを複数シーケンスに共有できず、
`GGML_ASSERT(ubatch->n_seq_id[i] == 1 && "PLE n-gram embeddings do not support tokens shared by multiple sequences")`
で上流・v1.5 とも異常終了します（モデル実装側の制約で、v1.5 の改造とは無関係）。
そこで、**バッチの組み方だけ**（共通プレフィックスを共有せず各選択肢の全文を 1 シーケンスとして入力）を変えた
スクラッチ版を上流・v1.5 の両方でビルドして計測しました。採点式（acc_norm）は上流コードのままです。
パッチ（`hellaswag_no_shared_prefix.patch`、81 行）とログは[標準ベンチマークのレポート](https://github.com/lykeion-dev/qwen4-llamacpp-tuning/blob/main/reports/standard-bench-20261226/REPORT.md)に公開しています。

| 条件 | スコア（acc_norm、高いほど良い） | 95% 信頼区間 | 問題数 |
|---|---:|---:|---:|
| 未改造の上流（UD-IQ3_S） | 82.00%（328/400） | [77.94%, 85.46%] | 400 |
| v1.5-rmkq4（UD-IQ3_S） | **82.25%**（329/400） | [78.20%, 85.68%] | 400 |

- 差は 1 問分（+0.25 ポイント）で、400 問の標本誤差（95% 信頼区間の幅は約 ±3.7 ポイント）の範囲内です。品質は同等と読みます。
- 400 問は全 10,042 問の部分集合なので、他モデルの公開 acc_norm（全件など）と比べるときは標本誤差があります。

## 6. 参考: 実サーバーでの E2E（このプロジェクト固有の実用テスト）

ここからは**参考**です。本番と同じフラグ・同じ環境変数で `llama-server` を起動し、HTTP API（`/v1/chat/completions`）経由で
独自のお題（下記 4 種類）を送るテストで、本番構成（外部 Engram・LoRA・MTP・262,144 コンテキスト）の実用確認用です。
**他モデルとの比較には §3〜5 の標準ベンチマークを使ってください。** `llama-bench` の数値とは別物です。
すべて `cache_prompt=false`（プロンプトのキャッシュを使わない）、`-np 1`（同時 1 リクエスト）、
5 秒ごとに GTT/VRAM 使用量・空き RAM・GPU 温度を記録しています。

### 4 種類のテスト

1. **単発コーディング 1 問（`lcb:abc397_c`）** — LiveCodeBench v6（競技プログラミング風の Python コーディング問題集）の Medium 問題 1 問。
   貪欲法（temperature 0、top_k 1、seed 42、`reasoning_effort=low`）で最大 2048 トークン生成させ、出てきた Python コードを公式のユニットテスト 42 個で採点。
   測っているのは **生成速度（トークン/秒）** と **正解したか**。
2. **英語コーディング 3 問** — 同じ LiveCodeBench から選んだ 3 問（`lcb:abc398_c`、`lcb:abc390_c`、`lcb:abc397_c`）。
   同じ貪欲設定で、ただし **最大 512 トークン** に制限。各問のユニットテスト（42 / 43 / 42 個）で採点し、
   **3 問の生成速度の平均** と **正解数** を記録。短い上限でも最後までコードを書き切れるかを見るテストです。
   3 問のうち `lcb:abc397_c` は 1 のテストと同じ問題です（こちらは上限 512 の条件で再測）。
3. **日本語の説明文（`epoll`）** — 「epollの仕組みを日本語で簡潔に説明してください。」という固定の日本語プロンプト。
   貪欲法・最大 512 トークン。**生成速度** と、応答が日本語としてまともか（`epoll` に触れている、日本語が含まれる、置換文字 U+FFFD が含まれない、空でない）を確認。
4. **24K×2（長文プロンプトの連続処理）** — 約 23,700 トークンの長い文書＋質問を **2 回続けて** 送るテスト。
   1 回目は `max_tokens=1`（prefill の時間だけを測り、生成はさせない）。2 回目は先頭行だけ変えた同じ長さのプロンプトを送り
   （プロンプトキャッシュにヒットさせないため）、最大 512 トークン生成させて、**prefill の時間** と **長文処理後の生成速度** を測ります。
   同じプロセスで長文処理を繰り返したときに遅くなる現象（prefill drain で対策したもの）が起きていないかも確認します。

### 結果（E2E）

| テスト | 指標 | 未改造の上流 | v1.5-rmkq4 | 差（速度） |
|---|---|---:|---:|---:|
| 単発コーディング 1 問 `lcb:abc397_c`（最大 2048） | 生成速度 / 判定 | **28.52 トークン/秒**（338 トークン） / 合格 42/42 | 27.60 トークン/秒（361 トークン） / 合格 42/42 | −3.23% |
| 英語コーディング 3 問（最大 512） | 生成速度の平均 / 正解数 | 29.15 トークン/秒 / 2/3 | **30.65 トークン/秒 / 3/3** | **+5.15%** |
| └ `lcb:abc398_c` | 生成速度 | 27.63 トークン/秒 | **30.95 トークン/秒** | +11.99% |
| └ `lcb:abc398_c` | 判定 | コードを出せず失敗（512 上限・出力 0 文字） | **合格 42/42**（124 トークンで完了） | — |
| └ `lcb:abc390_c` | 生成速度 / 判定 | 29.59 トークン/秒 / 合格 43/43 | 30.50 トークン/秒 / 合格 43/43 | +3.08% |
| └ `lcb:abc397_c` | 生成速度 / 判定 | 30.24 トークン/秒 / 合格 42/42 | 30.52 トークン/秒 / 合格 42/42 | +0.91% |
| 日本語 `epoll`（最大 512） | 生成速度 | **21.37 トークン/秒**（MTP 採択率 52.2%） | 20.10 トークン/秒（MTP 採択率 43.5%） | −5.96% |
| 24K×2 の 1 回目（prefill） | 23,666 トークンの処理時間 | **101.47 秒**（233.2 トークン/秒） | 104.60 秒（226.2 トークン/秒） | +3.09%（v1.5 が遅い） |
| 24K×2 の 2 回目（prefill） | 23,641 トークンの処理時間 | **100.55 秒**（235.1 トークン/秒） | 103.12 秒（229.3 トークン/秒） | +2.55%（v1.5 が遅い） |
| 24K×2 の 1 回目 → 2 回目の変化 | 秒数の変化率 | −0.91% | −1.42% | 参考（両方とも劣化なし） |
| 24K 処理後の文章生成 | 生成速度 | 27.80 トークン/秒（MTP 採択率 90.4%） | **27.91 トークン/秒**（MTP 採択率 85.9%） | +0.38% |
| 起動 → `/health` が 200 を返すまで | 起動時間 | 24.18 秒 | 28.18 秒 | 参考（判定対象外） |
| 稼働中の最大 GTT / 最高温度 / 最小空き RAM（5 秒間隔の監視） | 資源 | 22.91 GiB / 75.0 ℃ / 4,279 MiB | 22.96 GiB / 74.0 ℃ / 4,167 MiB | 参考（判定対象外） |

- 両方とも GPU のエラー（dmesg の GPU 異常・DeviceLost）は **0 件**（計測前後の増分なし）。
- 「英語コーディング 3 問」の差の内訳: 未改造の上流は `lcb:abc398_c` で 512 トークンの上限に達し、推論テキストだけで使い切って
  最終回答（コードブロック）を出せずに 2/3 どまりでした（`content` は 0 文字）。v1.5 は 124 トークンでコードを出し切り 3/3 になります。
  3 問の合計生成トークン数も 1,092 → 727 に減り、合計生成時間は 37.8 秒 → 23.7 秒（−37%）でした。

### まとめるとどう読むか

- **標準ベンチマーク（他モデルとも比べやすい）**:
  - prefill が大きく改善（`llama-bench` pp512 +42.6%、pp2048 +38.3%）。decode はほぼ同等（tg32 +0.8%、tg128 +0.9%）。
  - 品質は上流と同等（HellaSwag 82.00% → 82.25% で 1 問差）。
  - フル精度 BF16 の参考値（CPU 実行）: `llama-bench` pp512 7.11、pp2048 20.08 トークン/秒（1 回、`--no-warmup`）。GPU に載らないため UD-IQ3_S の GPU 値とは比較不可、tg は未計測。
  - Qwen 公式公称ベンチマーク（当方未再計測）: GPQA 86.9、DeepSWE v1.1 61.8、Terminal Bench 4.1 21.2 など 12 項目（§4-2）。
- **参考: 本番サーバーでの E2E（独自のお題）**:
  - 英語コーディング 3 問は正解数 2/3 → 3/3、生成速度も +5.2%。24K 長文処理後の生成速度はほぼ同等（+0.4%）。
  - 単発コーディング 1 問（−3.2%）、日本語の説明文（−6.0%）、24K トークンの prefill 時間（+2.6〜3.1%）はやや遅い。
    MoE の K10 化と prefill drain の待ち合わせが、短い生成や長文 prefill では少しコストになります。
- **注意**:
  - 1 台・1 回の実測です（`llama-bench` は 5 回の平均 ± 標準偏差）。ハードウェアやドライバが変われば絶対値は変わります。
  - Qwen 公式の公称ベンチマークは Qwen 自身の評価環境・設定での値であり、当方の UD-IQ3_S / Radeon 680M 実行の数値ではありません（直接比較不可）。
  - HellaSwag は llama.cpp 既定の 400 問部分集合で、標準コマンドが Qwen4 の PLE 非対応で動かないため、
    バッチ共有だけをやめたスクラッチ版で計測しました（採点式は上流のまま）。
  - コーディング 3 問は 3 問だけの結果です。もっと大きな 12 問セット（LiveCodeBench Medium 6 問 + BigCodeBench-Hard 6 問）では
    v1.0〜v1.5 を通じて 9/12 を維持しています。MoE の K10 を外した構成では、この 3 問は 3/3 → 2/3 に落ちました。
  - 24K×2 は、未改造の上流が「繰り返すと +35% 遅くなる」条件を完全には再現しなかったため参考値です
    （今回の 2 回連続では上流も劣化せず −0.9%）。

## 7. 用語集

| 用語 | 説明 |
|---|---|
| **tok/s（トークン/秒）** | 1 秒あたりに処理・生成できるトークン数。大きいほど速い |
| **prefill** | 入力文をまとめて処理する工程。長文ほど時間がかかる |
| **decode** | 出力を 1 トークンずつ生成する工程 |
| **HellaSwag / acc_norm** | 4 択の常識推論ベンチマークと、長さ正規化した平均対数尤度による正答率（%）。高いほど良い |
| **llama-bench / llama-perplexity** | llama.cpp に付属する標準の速度計測ツール / 評価ツール（HellaSwag 等） |
| **MTP（Multi-Token Prediction）** | モデル内蔵の「先読みヘッド」で次のトークンの候補を出し、まとめて検証する投機的デコード。**MTP 採択率**は先読み候補のうち採用された割合 |
| **投機的デコード** | 候補を先に作ってからまとめて検証し、当たった分だけ一気に出力を進める高速化手法 |
| **Suffix（Hybrid SuffixDecoding）** | 生成中の履歴から直前と同じ並びを探し、その続きを候補にする投機的デコードの方式 |
| **EVICT** | Suffix と MTP の候補作りのうち、期待される採択数 ÷ コストが高い方を選ぶ仕組み |
| **MoE / エキスパート / K10** | Mixture-of-Experts。トークンごとに一部のエキスパートだけを使う。K10 は 1 トークンあたり 10 エキスパート使う設定（既定は 8） |
| **GDN / QSA** | モデルの注意機構。GDN = 固定長の状態を持つ線形注意、QSA = 参照するトークンを 512 ブロック単位に絞る疎な注意 |
| **GTT** | GPU がシステム RAM を借りて使うメモリ領域（ここでは 26 GiB を設定）。VRAM は GPU 専用メモリで、この機では 0.5 GiB |
| **GiB / MiB** | バイナリ単位（1 GiB = 2^30 バイト ≈ 1.074 GB、1 MiB = 2^20 バイト）。GPU メモリや RAM の量はこの単位で書いている |
| **DP4A** | GPU の整数ドット積命令。この環境の Mesa RADV では不具合の原因になるため無効化が必須 |
| **LoRA** | モデルに追加する小さな追加重み（ここでは日本語の応答品質を補正するもの） |
| **Engram / PLE** | モデルとは別ファイルで提供される巨大な埋め込みテーブル（モデル内蔵の PLE もある） |
| **GGUF** | llama.cpp で使うモデルファイル形式（量子化された重みの入れ物） |
| **RADV** | Mesa のオープンソース AMD Vulkan ドライバ |
| **RDNA2 / GFX1033 / CU** | AMD の GPU 世代（RDNA2）、その型番（GFX1033）、計算ユニットの数（CU。680M は 12） |

## 8. レポート

- 標準ベンチマーク（llama-bench / HellaSwag）: https://github.com/lykeion-dev/qwen4-llamacpp-tuning/blob/main/reports/standard-bench-20261226/REPORT.md
- フル精度 BF16 の `llama-bench`（CPU）と Qwen 公式公称ベンチマーク: https://github.com/lykeion-dev/qwen4-llamacpp-tuning/blob/main/reports/fullprec-bench-20261226/REPORT.md
- 未改造の上流 vs v1.5 の詳細レポート: https://github.com/lykeion-dev/qwen4-llamacpp-tuning/blob/main/reports/final-bench-vanilla-v15/REPORT.md
- v1.5 本番化（Task 33）: https://github.com/lykeion-dev/qwen4-llamacpp-tuning/blob/main/reports/task33-v15-final/REPORT.md
- 一次資料（全 33 タスクの通史）: https://github.com/lykeion-dev/qwen4-llamacpp-tuning/blob/main/docs/article-primary-source.md
- Hugging Face dataset: https://huggingface.co/datasets/QuestaLab/qwen4-llamacpp-tuning
