# BSAI-WanGP-Magi2

**A reproducible, benchmarked workflow for running Mantis / MAGI-2 (114 B MoE, with audio) on a single 24 GB GPU via WanGP.**

1080p, 10 seconds, with sound — in about 1h33m per clip.

![refiner 1080p output frame](samples/refiner_1080p_frame.jpg)

中文说明见 [README.zh-CN.md](README.zh-CN.md)。

---

## Why this exists

The stock ComfyUI path cannot run Magi2 on a 24 GB card: the MoE expert bank needs
56.95 GB resident, which is more than the whole card. No offload strategy fixes that.

WanGP (mmgp) uses **streaming scheduling** instead — experts are swapped in on demand,
peak VRAM drops to 12.5 GB. It is slower, but it runs.

This repo pins down every piece that had to be solved to make that path work:
configs, scripts, the mandatory kernel patch, and the measured numbers.

## Measured on RTX 4090 24 GB

| Stage | Resolution | Steps | Time | Peak VRAM |
|---|---|---|---|---|
| Stage 1 preview | 896×512 | 100 | 1h17m21s | 8.98 GB |
| Stage 2 refiner | 1920×1088 | 5 | 15m31s | 12.5 GB |
| **Total** | — | — | **~1h33m** | — |

Output: 1904×1088 / 25 fps / 249 frames / 9.96 s / 63 MB, with an AAC audio track.

Full breakdown in [docs/benchmark.md](docs/benchmark.md).

## Quick start

```powershell
# 0. install WanGP + deps (see docs/deploy.md)

# 1. MoE kernel patch -- mandatory on Ada / Ampere
cd patches
.\apply_patch.ps1 -WanGP "C:\path\to\WanGP"

# 2. sanity check
cd ..\scripts
.\check_env.ps1

# 3. run both stages
.\run_pipeline.ps1
```

Or run the stages separately so you can pick a good preview before paying for the refiner:

```powershell
.\run_preview.ps1
.\run_refiner.ps1 -PreviewVideo "D:\models\magi2\outputs\xxx.mp4"
```

## Layout

```
workflows/    runnable process configs
  01_preview_896x512_100steps.json   main preview profile
  02_refiner_1080p_5steps.json       refiner profile (path injected by script)
  03_preview_720p_4steps.json        fast composition check

scripts/      runners
  check_env.ps1                      environment check
  run_preview.ps1                    stage 1
  run_refiner.ps1                    stage 2
  run_pipeline.ps1 / .bat            both stages

patches/      required kernel patch
  expert_dense_triton-block-config.diff  what changes and why
  apply_patch.ps1                        idempotent applier

docs/
  deploy.md     install steps + troubleshooting
  benchmark.md  full measurements

samples/      sample output frame
```

## Three things that will bite you

**1. Without the patch, it crashes during MoE.**
Ada/Ampere cap shared memory at 101376 bytes per block; upstream's 128-row tile asks for
122880. The patch widens the condition to `major == 12 or major < 9` so those GPUs use the
64-row tile.

**2. Clear the GPU before running the refiner.**
With another process idling at 14 GB, the refiner hits the 24 GB ceiling and drops from
113 s/step to 145 s/step. Clearing it returns peak VRAM to 12.5 GB immediately.

**3. Audio loses about one notch.**
The refiner re-encodes the preview's audio: mean −29.7 dB / max −8.9 dB, versus −24.4 / −0.2
for the raw preview. Run loudness normalization before publishing.

## Where the time goes

About 23 minutes of fixed overhead (7 min weight load + 6 min text encode + 16 min audio VAE)
is independent of step count. That is why 4 steps takes 24m47s while 100 steps takes 1h17m21s —
**use 4 steps to test composition, go straight to 100 for a keeper, don't bother with mid-range counts.**

## Limitations

- Measured on a single 24 GB card (RTX 4090) only. More VRAM is faster; less will not fit.
- Weights sat on a 75 MB/s USB HDD here, which bottlenecks loading. NVMe saves ~6 min.
- 1080p output is 1904×1088 — 16 px trimmed on the right for alignment, upstream behavior.
- The `magi2_1080p` single-pass architecture exists but is untested here, so no config is shipped for it.

## License

Apache-2.0. WanGP and the Mantis / MAGI-2 weights carry their own licenses.
