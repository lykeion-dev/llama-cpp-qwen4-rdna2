# llama.cpp patch for Qwen4-35B-A3B on Radeon 680M (RDNA2 / Vulkan) — v1.5-rmkq4

Qwen4-35B-A3B（`qwen4exp`）を、32 GB RAM の小型 PC（Ryzen 7 7735HS + **Radeon 680M** 内蔵 GPU）の **Vulkan** 上で
実用速度で動かすための **llama.cpp 累積パッチ（v1.5-rmkq4）** と本番設定です。
上流 llama.cpp `bca9a7498343cf3d1cad20b44190d10b91b04db3` にパッチを 1 本当てるだけで、本番 v1.5-rmkq4 のソースを再現できます。

## ひとことで（未改造の上流 llama.cpp との比較）

同じモデル（Qwen4-35B-A3B UD-IQ3_S）・同じ実行設定・同じ 1 台で測った結果です。
**「未改造の上流」は、特記ない限り未改造の上流 llama.cpp `bca9a749` を本番と同じ量子化 UD-IQ3_S で動かした値**です。
フル精度 BF16 の `llama-bench`（CPU 実行）と Qwen 公式の公称ベンチマークは下の注記と `docs/benchmarks.md` に別掲しています。
上の表は llama.cpp 標準ツールで測った**標準ベンチマーク**（他モデル・他環境とも比べやすい指標）、下の表は本番と同じフラグで
`llama-server` を起動して HTTP 経由で測った**参考値（このプロジェクト固有の実用テスト）**です。

### 標準ベンチマーク（UD-IQ3_S）

| 何を測ったか | 未改造の上流 | v1.5-rmkq4 | 差 |
|---|---:|---:|---:|
| 512 トークンのプロンプト処理速度（`llama-bench` pp512） | 164.4 トークン/秒 | **234.5 トークン/秒** | **+42.6%** |
| 2048 トークンのプロンプト処理速度（`llama-bench` pp2048） | 198.8 トークン/秒 | **275.0 トークン/秒** | **+38.3%** |
| 32 トークンの文章生成速度（`llama-bench` tg32） | 20.78 トークン/秒 | **20.93 トークン/秒** | **+0.8%** |
| 128 トークンの文章生成速度（`llama-bench` tg128） | 20.97 トークン/秒 | **21.17 トークン/秒** | **+0.9%** |
| HellaSwag acc_norm 400 問（高いほど良い） | 82.00% | **82.25%** | +0.25 pt（1 問分、実質同等） |

- `llama-bench` は 5 回反復の平均 ± 標準偏差。HellaSwag は llama.cpp 既定の 400 問ランダム部分集合。
- 参考（UD-IQ4_XS）: pp512 169.8 → **242.3**（+42.7%）、pp2048 206.0 → **278.2**（+35.1%）、tg128 19.92 → 19.97（+0.2%）。
- 参考（**フル精度 BF16**、未改造の上流、CPU 実行）: `llama-bench` pp512 **7.11**、pp2048 **20.08** トークン/秒（各 1 回、`--no-warmup`、`-dev none -ngl 0`）。
  BF16 は 105.06 GiB で GPU の GTT 26 GiB に載らないため CPU/NVMe 実行であり、UD-IQ3_S の GPU 値とは比較できません。tg は未計測。
  [フル精度 BF16 のレポート](https://github.com/lykeion-dev/qwen4-llamacpp-tuning/blob/main/reports/fullprec-bench-20261226/REPORT.md) を参照。
- **Qwen 公式公称ベンチマーク**（当方未再計測の引用値）: GPQA 86.9、DeepSWE v1.1 61.8、Terminal Bench 4.1 21.2、NL2Repo 51.7 など 12 項目。
  詳細な表と出典は `docs/benchmarks.md` を参照。Qwen 自身の評価環境での値で、当方の量子化・改造版とは直接比較できません。
- HellaSwag は llama.cpp 標準の `--hellaswag` が Qwen4 の PLE 非対応で動かないため、共通プレフィックスの共有だけをやめた
  スクラッチ版で計測（採点式 acc_norm は上流のまま）。詳細とパッチは `docs/benchmarks.md` と
  [標準ベンチマークのレポート](https://github.com/lykeion-dev/qwen4-llamacpp-tuning/blob/main/reports/standard-bench-20261226/REPORT.md) を参照。

### 参考: 本番サーバー設定での実用テスト（このプロジェクト固有のお題）

| 何を測ったか | 未改造の上流 | v1.5-rmkq4 | 差 |
|---|---:|---:|---:|
| 英語コーディング 3 問（平均生成速度） | 29.15 トークン/秒（2/3 正解） | **30.65 トークン/秒（3/3 正解）** | **+5.2%** |
| 単発コーディング 1 問（LiveCodeBench Medium の `abc397_c`） | **28.52 トークン/秒**（正解） | 27.60 トークン/秒（正解） | −3.2% |
| 日本語の説明文（`epoll` のお題） | **21.37 トークン/秒** | 20.10 トークン/秒 | −6.0% |
| 24K トークンの長文プロンプト処理（2 回連続の 2 回目。1 回目は +3.1%） | **100.55 秒** | 103.12 秒 | +2.6%（v1.5 がやや遅い） |
| 24K トークンの長文を処理した後の文章生成 | 27.80 トークン/秒 | **27.91 トークン/秒** | **+0.4%** |

各テストの内容・数字の読み方・用語は [`docs/benchmarks.md`](docs/benchmarks.md) にまとめています。

## 収録物（v1.5-rmkq4 のみ）

| パス | 内容 |
|---|---|
| `patches/v1.5-rmkq4.patch` | **上流 `bca9a749` → `v1.5-rmkq4` の累積パッチ**。12 ファイルを変更（+1255 / −37 行、83,765 B、SHA-256 `e597af3fc43b2fd2fcc73084a2ad6ad180f118ba8e629fe4df33c858f728eb09`）。`git apply` で適用 |
| `patches/v1.5_prod_clean.patch` | 参考: v1.4→v1.5 の 1 行差分（`rm_kq = 4` 移動、717 B）。単体では v1.5 にならない |
| `config/env/iq4xs-q8engram.env` | v1.5 本番の環境変数ファイル（1,083 B、SHA-256 `91776aab…9b33`、**API キーは含みません**） |
| `config/run-qwen4.sh` | 起動スクリプト（`--api-key-file /etc/llama-qwen4/api.key` を渡す前提） |
| `docs/benchmarks.md` | ベンチマークの内容・用語・結果 |
| `LICENSE` | 上流 llama.cpp の MIT ライセンス |

## v1.5-rmkq4 の再現手順

```bash
git clone https://github.com/ggml-org/llama.cpp
cd llama.cpp
git checkout bca9a7498343cf3d1cad20b44190d10b91b04db3
git apply /path/to/patches/v1.5-rmkq4.patch
cmake -G Ninja -B build -DCMAKE_BUILD_TYPE=Release -DGGML_VULKAN=ON -DGGML_NATIVE=ON -DGGML_OPENMP=ON
cmake --build build -- -j$(nproc)
```

- 検証済み: パッチ適用後のソースツリーを本番 v1.5-rmkq4 と全ファイル比較し、**5,247 ファイルすべて一致（差分 0）**。
- 検証時のビルド成果物 SHA-256（参考）: `libggml-vulkan.so.1.3.0` = `bacdc71d…7b33`、`libllama-server-impl.so` = `7ed25fac…1d87`、`libllama-common.so.1.2.0` = `c495b467…5208`。
  コンパイラや環境が違えばバイナリの SHA-256 は変わります。

## v1.5-rmkq4 は何を変えているか

環境変数を付けなければ既定 off になるものはその旨を明記しています。
**投機的デコード** とは、次の数トークンの候補を先に作ってからまとめて検証し、当たった分だけ一気に出力を進める高速化手法です。

| 変更 | 何をするか | 既定（env 未設定時） |
|---|---|---|
| **`rm_kq = 4`（`rm_iq = 8`）** — v1.5 の主変更 | Vulkan の小バッチ（decode）用「量子化重み × ベクトル」カーネルで、1 ワークグループが受け持つ重み行列の行数（`rm_kq`）を決める値。上流では 4 は古い GCN 向け分岐にしかなく、RDNA2 では既定の 2 行だった。これを AMD 全般で 4 行に広げる 1 行（`ggml-vulkan.cpp`、+1/−1）。IQ 系量子化は `rm_iq = 2 × rm_kq` で 4 → 8 行。**decode のカーネルだけに効き、prefill の行列積には効かない** | AMD で常に有効 |
| **MoE 校正（K10）** | 生成（decode）時の層 16 以降・1 ステップ 8 トークン以下のときだけ、使うエキスパート数を既定の 8 個から 10 個に増やし、重みは選んだ上位 10 個で正規化する。対応 env: `QWEN4_MOE_K_EXEC=10`（実行するエキスパート数）、`QWEN4_MOE_K_NORM=10`（正規化に使う上位エキスパート数）、`QWEN4_MOE_MIN_LAYER=16`（16 層目以降）、`QWEN4_MOE_MAX_TOKENS=8`（1 ステップ 8 トークン以下）。prefill には効かない | off（モデル既定の k=8） |
| **Hybrid SuffixDecoding + EVICT** | 投機的デコードの候補を「生成中の履歴から直前と同じ 3 トークン以上の並び（`MIN_MATCH=3`）を探し、その続きを候補にする Suffix 方式」と「モデル内蔵の MTP ヘッド」の 2 系統から作り、期待される採択数 ÷ コスト（`QWEN4_EVICT_*` の係数）が高い方を毎ステップ選ぶ。Suffix を選んだステップでは MTP の先読みをスキップする | off（`QWEN4_HYBRID_SUFFIX=1` で有効） |
| **slot LoRA サイドカー** | スロット保存時に有効な LoRA アダプタを `<slot>.lora`（JSON）として併せて書き、復元時に現在の LoRA 設定と照合して元に戻す。これが無いと、復元の最初のリクエストで `cache_n=0` となり、保存しておいた長い前置きを全部計算し直していた。不一致・欠損時は安全に再計算へフォールバックする | 保存・復元時に常に有効 |
| **prefill の per-submit drain（コマンドごとの完了待ち）** | prefill のグラフでは、Vulkan への各コマンド提出（submit）の直後に完了待ち（fence wait）を入れる。特定の条件（同じプロセスで 24K 級の prefill を繰り返すと 2 回目以降が約 +35% 遅くなる）の速度劣化を防ぐ対策 | off（`QWEN4_VK_PREFILL_DRAIN_MODE=submit` で有効。`submit` は「提出ごとに待つ」モード名で、他に `off` / `graph_end` がある） |

このほか、CPU の時間内訳を取るための計測フック（`include/qwen4-gap-profile.h` ほか）も含まれますが、すべて既定 off で本番では使いません。

## 実行に必要なもの

| 種類 | 使ったもの | 入手元 |
|---|---|---|
| ベースモデル | `Qwen/Qwen4-35B-A3B` | Hugging Face |
| GGUF 量子化 | `Qwen4-35B-A3B-UD-IQ3_S`（Shard1 約 17 GiB。`--ple` 併用時は Shard2 は読み込まれず、外部 Engram に置き換わる） | `unsloth/Qwen4-35B-A3B-GGUF`（Shard2 は UD-IQ4_XS と同一ファイルで symlink 可） |
| Engram（PLE） | `Qwen4-35B-A3B-engram-Q8_0.gguf_file`（約 20 GiB） | 配布元の Engram GGUF |
| LoRA | `qwen4-35b-a3b-multilingual-fix.gguf`（17.3 MiB、日本語の応答品質を補正するための LoRA） | `LPFchan/Qwen4-35B-A3B-Multilingual-Fix-LoRA` |

モデル重み・LoRA はこのリポジトリには含みません。各配布元のライセンスに従ってください。
`config/env/iq4xs-q8engram.env` の `MODEL_PATH` / `--ple` / `--lora` のパスは実機の例なので、環境に合わせて書き換えます。

### 主なフラグの意味（`config/run-qwen4.sh` と env より）

- `--ple <file>`: 外部 Engram（PLE）GGUF を使う指定。`-ot per_layer_token_embd=CPU`: 埋め込みテーブルを CPU 側に置く指定。
- `--spec-type draft-mtp --spec-draft-n-max 2`: モデル内蔵の MTP ヘッドを投機的デコードの候補作りに使い、1 ステップで先読みする最大トークン数を 2 にする指定。
- `-ngl 999`: 全層を GPU（GTT）に載せる。`-c 262144`: コンテキスト長 256K。`-fa on`: Flash Attention を有効化。`-ctk/-ctv q8_0`: KV キャッシュを 8 bit 量子化。
- `-np 1`: スロット 1（同時に 1 リクエスト）。`-b 2048 -ub 2048`: バッチ／マイクロバッチ 2048 トークン。`--cache-ram 3072`: プロンプトキャッシュに RAM を最大 3 GiB 使う。

## 重要な注意（この環境で必須）

- **`GGML_VK_DISABLE_INTEGER_DOT_PRODUCT=1` は必須です。** これは GPU の整数ドット積命令（DP4A）を使う Vulkan カーネルを無効にする設定です。
  これを付けないと、Mesa 26.3.2 の RADV ドライバで `GCVM_L2_PROTECTION_FAULT`（`mul_mat_vecq.comp` が未マップの GPU 仮想アドレスにアクセス）→ GPU リセット → 利用不能、が起きます。
  上流 llama.cpp でも再現しました。
- 検証中は本番サービスを止め、`llama-server` は 1 プロセスだけで動かします。スロット数も 1 にします（`-np 1`、同時 1 リクエスト）。GPU がリセットされた後は再起動が必要です。
- 本番では `RADV_DEBUG` などの診断環境変数を使いません。
- API キーは環境変数に書かず、別ファイル（`--api-key-file`）で渡します。

## 関連リンク

- Hugging Face モデルカード（同じ説明）: https://huggingface.co/QuestaLab/qwen4-llamacpp-rdna2
- 記事用の一次資料・詳細レポート: https://github.com/lykeion-dev/qwen4-llamacpp-tuning
- Hugging Face dataset: https://huggingface.co/datasets/QuestaLab/qwen4-llamacpp-tuning
- ベースの llama.cpp: https://github.com/ggml-org/llama.cpp

## ライセンス

MIT（上流 llama.cpp の派生。`LICENSE` 同梱）。
