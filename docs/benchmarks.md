# ベンチマーク（v1.5-rmkq4）

検証機: Ryzen 7 7735HS / Radeon 680M (RADV REMBRANDT, GFX1033, RDNA2, 12 CU) / 32 GB DDR5-4800 / GTT 26 GiB / VRAM 0.50 GiB /
Mesa 26.3.2-arch1.1 / kernel 7.3.9-arch1-1 / EndeavourOS。
モデル: `Qwen4-35B-A3B-UD-IQ3_S`（256 experts）+ Engram Q8_0 + multilingual-fix LoRA + `draft-mtp n-max 2`。
両者とも `GGML_VK_DISABLE_INTEGER_DOT_PRODUCT=1`（Mesa 26.3.2 RADV の GPUVM fault 回避のため必須）。

## 素の上流 `bca9a749` vs v1.5-rmkq4

条件: CTX 262144、`-b 2048 -ub 2048`、`-ctk/-ctv q8_0`、`-np 1`、`--cache-ram 3072`、`--ple` Engram Q8_0、`--lora`、
`--spec-type draft-mtp --spec-draft-n-max 2`。v1.5 は本番 env（`config/env/iq4xs-q8engram.env`）。

### llama-bench（`-r 5`、既定 warmup、`-ot per_layer_token_embd=CPU`、PLE/LoRA/MTP なし）

| テスト | 素の上流 | v1.5-rmkq4 | Δ |
|---|---:|---:|---:|
| pp512 (tok/s) | 165.014 ± 1.513 | **233.110 ± 2.635** | **+41.27%** |
| tg128 (tok/s) | 20.783 ± 0.036 | **21.083 ± 0.012** | **+1.44%** |

環境変数のアブレーション（同一 v1.5 バイナリ、`-r 3`）:

| 構成 | pp512 tok/s | tg128 tok/s |
|---|---:|---:|
| DP4A 無効のみ | 165.187 | 21.639 |
| + prefill drain（submit/32） | 235.465 | 21.804 |
| + MoE K10/N10/L16/MAX8 | 164.808 | 21.145 |
| + Hybrid Suffix / EVICT | 164.851 | 21.692 |
| 本番フル env（v1.5） | 233.11 | 21.08 |

- pp512 の差は **prefill per-submit drain** の有無でほぼ説明できる。
- tg128 は `rm_kq=4` の +4.1% を MoE K10 化の −2.6% がほぼ打ち消している。

### E2E サーバー（127.0.0.1:18080、本番同一フラグ、`cache_prompt=false`）

| テスト | 素の上流 | v1.5-rmkq4 | Δ |
|---|---:|---:|---:|
| G1 `lcb:abc397_c`（greedy, max 2048） | 28.518 t/s（338 tok、42/42 PASS、MTP 92.8%） | 27.598 t/s（361 tok、42/42 PASS、MTP 86.8%） | −3.23% |
| 固定英語 3 問 平均 | 29.153 t/s、**2/3**（1,092 tok、37,783 ms） | **30.653 t/s、3/3**（727 tok、23,674 ms） | **+5.15%** |
| └ `lcb:abc398_c` | 27.631 / NO_CODE_BLOCK（512 上限） | 30.946 / PASS 42/42（124 tok） | +11.99% |
| └ `lcb:abc390_c` | 29.585 / PASS 43/43 | 30.498 / PASS 43/43 | +3.08% |
| └ `lcb:abc397_c` | 30.242 / PASS 42/42 | 30.516 / PASS 42/42 | +0.91% |
| 日本語 epoll（greedy, max 512） | 21.369 t/s（MTP 52.2%、2.04 tok/step、smoke OK） | 20.096 t/s（MTP 43.5%、1.86 tok/step、smoke OK） | −5.96% |
| 24K×2 Run1 prefill | 101.47 s（233.23 t/s） | 104.60 s（226.25 t/s） | +3.09%（v1.5 が遅い） |
| 24K×2 Run2 prefill | 100.55 s（235.12 t/s） | 103.12 s（229.26 t/s） | +2.55%（v1.5 が遅い） |
| Run1→Run2 Δ | −0.908% | −1.420% | — |
| 24K 後デコード | 27.802 t/s（MTP 90.4%） | 27.907 t/s（MTP 85.9%） | +0.38% |
| 起動→health 200 | 24.176 s | 28.182 s | — |
| GTT peak / 最高温度 / 最小 MemAvail | 22.9118 GiB / 75.0 ℃ / 4,279 MiB | 22.9618 GiB / 74.0 ℃ / 4,167 MiB | — |

両条件とも dmesg GPU 異常 2→2（増分 0）、DeviceLost 0、abort 0。

## レポート

- 素の上流 vs v1.5: https://github.com/lykeion-dev/qwen4-llamacpp-tuning/blob/main/reports/final-bench-vanilla-v15/REPORT.md
- v1.5 本番昇格（Task 33）: https://github.com/lykeion-dev/qwen4-llamacpp-tuning/blob/main/reports/task33-v15-final/REPORT.md
- 一次資料（全 33 タスクの通史）: https://github.com/lykeion-dev/qwen4-llamacpp-tuning/blob/main/docs/article-primary-source.md
- Hugging Face dataset: https://huggingface.co/datasets/QuestaLab/qwen4-llamacpp-tuning
