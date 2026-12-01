# BSAI-WanGP-Magi2

**在 24 GB 显存的单卡上，用 WanGP 跑通 Mantis / MAGI-2 Preview + Refiner 两段式的实测示例工作流。**

114 B MoE 参数、带音轨的 1080p 视频，一条 1 小时 33 分。

![refiner 1080p 输出帧](samples/refiner_1080p_frame.jpg)

---

## 为什么需要这个仓库

官方 ComfyUI 路线在 24 GB 卡上跑不动 Magi2：MoE 专家银行需要 56.95 GB 整块常驻显存，
这已经超过了整卡容量，任何 offload 策略都救不回来。

WanGP（mmgp）走的是**流式调度**：专家按需换入、层间流水，把峰值压到 12.5 GB。
代价是慢，但能跑。

这个仓库把那条路线上跑通的每一个环节固化下来：配置、脚本、必须打的补丁、实测数据。

## 实测结果

| 阶段 | 分辨率 | 步数 | 耗时 | 显存峰值 |
|---|---|---|---|---|
| Stage 1 preview | 896×512 | 100 | 1h17m21s | 8.98 GB |
| Stage 2 refiner | 1920×1088 | 5 | 15m31s | 12.5 GB |
| **合计** | — | — | **约 1h33m** | — |

输出：1904×1088 / 25 fps / 249 帧 / 9.96 s / 63 MB / 带 AAC 音轨。

完整数据（含固定开销拆解、显存曲线、画质对比）见 [docs/benchmark.md](docs/benchmark.md)。

## 快速开始

```powershell
# 0. 装好 WanGP 和依赖（见 docs/deploy.md）

# 1. 打 MoE kernel 补丁 —— Ada/Ampere 不打必崩
cd patches
.\apply_patch.ps1 -WanGP "C:\path\to\WanGP"

# 2. 自检
cd ..\scripts
.\check_env.ps1

# 3. 一键两段式
.\run_pipeline.ps1
```

也可以分段跑，方便先挑 preview 再决定要不要精修：

```powershell
.\run_preview.ps1
.\run_refiner.ps1 -PreviewVideo "D:\models\magi2\outputs\xxx.mp4"
```

## 目录

```
workflows/    可复现的 process 配置
  01_preview_896x512_100steps.json   主力预览档
  02_refiner_1080p_5steps.json       精修档（含占位符，由脚本注入路径）
  03_preview_720p_4steps.json        快速试构图档

scripts/      运行脚本
  check_env.ps1                      环境自检
  run_preview.ps1                    第一段
  run_refiner.ps1                    第二段
  run_pipeline.ps1 / .bat            一键两段式

patches/      必须打的补丁
  expert_dense_triton-block-config.diff  改动说明
  apply_patch.ps1                        幂等应用脚本

docs/
  deploy.md     部署步骤与排错
  benchmark.md  完整实测数据

samples/      输出样例帧
```

## 三个必须知道的坑

**1. 不打补丁会在 MoE 阶段直接崩。**
Ada/Ampere 的 shared memory 上限 101376 字节，upstream 的 128 行 tile 要 122880 字节。
`patches/apply_patch.ps1` 会把条件放开成 `major == 12 or major < 9`，让这些卡走 64 行 tile。

**2. 跑 refiner 前必须清场。**
实测别的进程空载占 14 GB 时，refiner 顶满 24 GB、单步从 113 s 劣化到 145 s。
清掉之后立刻回落到 12.5 GB。`check_env.ps1` 会检测并警告。

**3. 音轨会掉一档。**
refiner 的音轨是从 preview 重编码来的：mean −29.7 dB / max −8.9 dB，
preview 原始是 −24.4 / −0.2。要发布成品得再过一遍响度归一化。

## 时间花在哪

23 分钟的固定开销（装载 7 分 + 文本编码 6 分 + 音频 VAE 16 分）与步数无关。
所以 4 步要 24m47s，100 步要 1h17m21s——**试构图用 4 步，真要出片直接上 100 步，别在中间步数上纠结。**

## 已知限制

- 只测过单卡 24 GB（RTX 4090）。更大显存只会更快，更小的卡跑不动。
- 本机模型在 75 MB/s 的 USB 机械盘上，装载是瓶颈；换 NVMe 能省约 6 分钟。
- 1080p 输出是 1904×1088，右侧裁掉 16 px，这是上游对齐行为。
- `magi2_1080p` 一次跑完的架构存在，但本仓库未实测，因此不提供配置。

## 许可证

Apache-2.0。WanGP 与 Mantis / MAGI-2 权重遵循其各自许可。
