# llama.cpp patches for Qwen4-35B-A3B on Radeon 680M (RDNA2 / Vulkan) — v1.5-rmkq4

Qwen4-35B-A3B（`qwen4exp`）を **Radeon 680M（RDNA2 / Vulkan RADV）** 上の 32 GB RAM 環境で、
長文コンテキスト（最大 256K）でも実用速度で回すための **v1.5-rmkq4 のパッチと本番設定**です。

- ベース: 上流 llama.cpp **`bca9a7498343cf3d1cad20b44190d10b91b04db3`**
- **収録するのは v1.5-rmkq4 のみ**。累積パッチ 1 本を当てるだけで、本番 v1.5-rmkq4 のソースを再現できます。
- 検証機: Ryzen 7 7735HS / Radeon 680M (RADV REMBRANDT, GFX1033, RDNA2, 12 CU) / 32 GB DDR5-4800 / GTT 26 GiB / VRAM 0.50 GiB /
  Mesa 26.3.2-arch1.1 / kernel 7.3.9-arch1-1

## 収録物

| パス | 内容 |
|---|---|
| `patches/v1.5-rmkq4.patch` | **上流 `bca9a749` → `v1.5-rmkq4` の累積パッチ**（12 files, +1255/−37, 83,765 B, SHA-256 `e597af3fc43b2fd2fcc73084a2ad6ad180f118ba8e629fe4df33c858f728eb09`）。`git apply` で適用 |
| `patches/v1.5_prod_clean.patch` | 参考: v1.4→v1.5 の純粋 1 行差分（`rm_kq = 4` 移動、717 B、SHA-256 `3680b5e2…21fb3`）。単体では v1.5 にならない |
| `config/env/iq4xs-q8engram.env` | v1.5 本番の環境変数ファイル（1,083 B、SHA-256 `91776aab…9b33`、**API キーは含みません**） |
| `config/run-qwen4.sh` | 起動スクリプト（`--api-key-file /etc/llama-qwen4/api.key` を渡す前提） |
| `docs/benchmarks.md` | 素の上流 vs v1.5 のベンチマーク結果 |
| `LICENSE` | upstream llama.cpp の MIT ライセンス |

## v1.5-rmkq4 の再現手順

```bash
git clone https://github.com/ggml-org/llama.cpp
cd llama.cpp
git checkout bca9a7498343cf3d1cad20b44190d10b91b04db3
git apply /path/to/patches/v1.5-rmkq4.patch
cmake -G Ninja -B build -DCMAKE_BUILD_TYPE=Release -DGGML_VULKAN=ON -DGGML_NATIVE=ON -DGGML_OPENMP=ON
cmake --build build -- -j$(nproc)
```

- 検証済み: パッチ適用後のソースツリーは v1.5-rmkq4 と **5,247 ファイル完全一致（差分 0）**。
- 検証時のビルド成果物 SHA-256（参考）: `libggml-vulkan.so.1.3.0` = `bacdc71d…7b33`、`libllama-server-impl.so` = `7ed25fac…1d87`、`libllama-common.so.1.2.0` = `c495b467…5208`。
  コンパイラ・環境が異なればバイナリの SHA-256 は変わります。

## v1.5-rmkq4 に含まれる変更（累積パッチの内訳）

| 項目 | 内容 |
|---|---|
| **rm_kq=4（v1.5 の主変更）** | AMD で `rm_kq = 4`（`rm_iq = 2*rm_kq = 8`）。mat-vec カーネルの 1 ワークグループ行数変更（`ggml-vulkan.cpp` の 1 行 +1/−1） |
| MoE 校正 | `QWEN4_MOE_K_EXEC / K_NORM / MIN_LAYER / MAX_TOKENS` で decode の layer ≥16 の expert 採択を k=10（未設定 = 既定 k=8） |
| Hybrid SuffixDecoding + EVICT | 履歴の文字列一致から draft を作る Suffix 投機と、MTP とコスト比で選ぶ EVICT（`QWEN4_HYBRID_SUFFIX=1`） |
| slot LoRA サイドカー | slot 保存時に `<slot>.lora` を書き、cold restore で LoRA 設定を復元（`cache_n=0` 問題の修正、`server-context.cpp` +118） |
| prefill per-submit drain | `QWEN4_VK_PREFILL_DRAIN_MODE=submit` + `MIN_BATCH=32`。prefill グラフのみ各サブミッション後に fence drain。同一プロセス 2 回目以降の 24K prefill +35% 劣化を解消 |
| 計測フック（既定 off） | `include/qwen4-gap-profile.h` ほか。全 knob 未設定で従来と同一挙動 |

> 累積パッチは上記をすべて含みます（途中の未採用実験コードも env 既定 off のまま含まれるため、v1.5 ソースと完全一致します）。

## 実行に必要なもの

| 種類 | 例 | 入手元 |
|---|---|---|
| モデル本体 (GGUF) | `Qwen4-35B-A3B-UD-IQ3_S-00001/00002-of-00002.gguf` | `unsloth/Qwen4-35B-A3B-GGUF`（Shard2 は UD-IQ4_XS と共通 symlink 可） |
| Engram (PLE) | `Qwen4-35B-A3B-engram-Q8_0.gguf_file` | 配布元の Engram GGUF |
| LoRA | `qwen4-35b-a3b-multilingual-fix.gguf` | `LPFchan/Qwen4-35B-A3B-Multilingual-Fix-LoRA` |
| ベースモデル | `Qwen/Qwen4-35B-A3B` | Hugging Face |

モデル重み・LoRA はこのリポジトリには含みません。各配布元のライセンスに従ってください。
`config/env/iq4xs-q8engram.env` の `MODEL_PATH` / `--ple` / `--lora` のパスは実機の例なので、環境に合わせて書き換えます。

## 重要な注意（この環境で必須）

- **`GGML_VK_DISABLE_INTEGER_DOT_PRODUCT=1` は必須**です。外すと Mesa 26.3.2 RADV + `mul_mat_vecq.comp` 経路で
  `GCVM_L2_PROTECTION_FAULT`（未マップ VA `0x8000f0000000`）→ GPU reset → device wedged を起こします。
- 検証中は本番停止・`llama-server` 単一プロセス（`-np 1`）。GPU wedge 後はリブートが必要。
- 本番では `RADV_DEBUG` / `MESA_SHADER_CACHE_DISABLE` を使いません。
- API キーは env に書かず、別ファイル（例: `/etc/llama-qwen4/api.key`）を `--api-key-file` で渡します。

## ベンチマーク要約（素の上流 `bca9a749` vs v1.5-rmkq4、同一環境・同一フラグ）

| 指標 | 素の上流 | v1.5-rmkq4 | Δ |
|---|---:|---:|---:|
| `llama-bench` pp512 (tok/s) | 165.014 ± 1.513 | **233.110 ± 2.635** | **+41.27%** |
| `llama-bench` tg128 (tok/s) | 20.783 ± 0.036 | **21.083 ± 0.012** | **+1.44%** |
| E2E G1 `lcb:abc397_c` (tok/s) | 28.518 | 27.598 | −3.23% |
| E2E 固定英語 3 問 平均 (tok/s) | 29.153（2/3 正答） | **30.653（3/3 正答）** | **+5.15%** |
| E2E 日本語 epoll (tok/s) | 21.369 | 20.096 | −5.96% |
| E2E 24K×2 Run2 prefill | **100.55 s** | 103.12 s | +2.55% |
| E2E 24K 後デコード (tok/s) | 27.802 | 27.907 | +0.38% |

詳細は [`docs/benchmarks.md`](docs/benchmarks.md)。

## 関連リンク

- 記事用一次資料 & 全レポート: https://github.com/lykeion-dev/qwen4-llamacpp-tuning
- Hugging Face dataset（docs + reports）: https://huggingface.co/datasets/QuestaLab/qwen4-llamacpp-tuning
- Hugging Face model card: https://huggingface.co/QuestaLab/qwen4-llamacpp-rdna2
- ベース: https://github.com/ggml-org/llama.cpp

## ライセンス

MIT（upstream llama.cpp の派生。`LICENSE` 同梱）。
