# 部署 / Deploy

目标：在 24 GB 显存的卡上从零跑通 Mantis / MAGI-2 Preview + Refiner 两段式。

本机验证环境：RTX 4090 24 GB + Windows 11 + Python 3.11.9。

---

## 1. 前置

- NVIDIA 驱动 ≥ 550（需要 CUDA 13 运行时）
- Python 3.11.x（3.12 未验证）
- 磁盘：模型约 100 GB，建议放在 SSD

## 2. 获取 WanGP

```powershell
git clone https://github.com/DeepBeepMeep/Wan2GP.git WanGP
cd WanGP
```

如果 GitHub 直连不通，用镜像：

```powershell
git clone https://gh-proxy.com/https://github.com/DeepBeepMeep/Wan2GP.git WanGP
```

本机验证版本为 **v20.30**。

## 3. 建环境

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -U pip
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
```

关键包版本（本机实测组合，仅作对照）：

```
torch                2.10.0+cu130
triton-windows       3.7.1.post27
mmgp                 4.7.0
diffusers            0.36.0
transformers         4.54.0
gradio               5.29.0
numpy                2.1.2
```

PyTorch 走镜像会快很多：

```powershell
.\.venv\Scripts\python.exe -m pip install torch torchvision torchaudio `
  --index-url https://mirrors.aliyun.com/pytorch-wheels/cu130/
```

## 4. 打补丁（**必须**）

Ada（sm_89）和 Ampere（sm_86）的 shared memory 上限是 101376 字节，
而 upstream 的 MoE 专家 kernel 在非 sm_120 上会申请 122880 字节，Triton 直接拒绝启动：

```
out of resource: shared memory, Required 122880, Hardware limit 101376
```

不打这个补丁，视频会在 MoE 专家流式阶段崩掉。

```powershell
cd patches
.\apply_patch.ps1 -WanGP "C:\path\to\WanGP"
```

脚本是幂等的，会自动生成 `.orig` 备份。改动内容见 `expert_dense_triton-block-config.diff`。

## 5. 下载模型

全部放在 `WanGP\ckpts`。国内建议走 `hf-mirror.com`。

| 文件 | 大小 | 用途 |
|---|---|---|
| `magi2_preview_nvfp4.safetensors` | 66.9 GB | preview 主权重 |
| `magi2_refiner_int8_convrot.safetensors` | 7.91 GB | refiner 权重 |
| `Qwen3.5-27B/` | 25.08 GB | 文本编码器 |
| `stable-audio-open-1.0/` | 4.52 GB | 音频编码器 |
| `Wan2.2_VAE.safetensors` | 1.31 GB (fp16) | VAE |

直链模板：

```
https://hf-mirror.com/DeepBeepMeep/Magi_2/resolve/main/magi2_preview_nvfp4.safetensors
https://hf-mirror.com/DeepBeepMeep/Magi_2/resolve/main/magi2_refiner_int8_convrot.safetensors
```

> **为什么选 int8 而不是 bf16**：bf16 版 refiner 是 12.56 GB，int8_convrot 只有 7.91 GB。
> Ada 有原生 INT8 张量核，质量和速度都不吃亏，显存更宽松。

> **VAE 可以用 fp16 版省一半空间**：`Wan2.2_VAE.safetensors` 全精度 2.69 GB，
> fp16 版 1.31 GB。实测两者 196 个张量 key 完全一致、shape 零差异、
> 最大相对误差 4.7e-4，fp16 版可直接替代。

大文件下载如果多线程卡在某一段，可以停掉脚本用 curl 单连接按精确 Range 补那一段，
再重跑（前提是脚本支持断点续传）。

## 6. 环境变量

脚本会自动设置，手动运行时至少要：

```powershell
$env:HF_ENDPOINT="https://hf-mirror.com"
$env:HF_HUB_DISABLE_XET="1"
$env:PYTORCH_CUDA_ALLOC_CONF="expandable_segments:True"
```

## 7. 验证

```powershell
cd scripts
.\check_env.ps1
```

全部 `[OK]` 就可以跑。任何 `[FAIL]` 都别硬跑。

## 8. 运行

单段：

```powershell
.\run_preview.ps1
.\run_refiner.ps1 -PreviewVideo "D:\models\magi2\outputs\xxx.mp4"
```

一键两段式：

```powershell
.\run_pipeline.ps1
```

或直接双击 `run_pipeline.bat`。

**跑之前清空显存占用**。实测别的进程占 14 GB 时，refiner 会顶满 24 GB、
单步从 113 s 掉到 145 s。脚本会检测并给出警告。

## 常见问题

**Q: 报 `out of resource: shared memory`**
A: 没打补丁，回到第 4 步。

**Q: 视频出来但没声音**
A: 检查 `audio_prompt_type` 是否为 `"K"`，以及 prompt 里有没有描述声音。
Magi2 是音视频联合生成，音轨和画面来自同一次采样。

**Q: refiner 报 video_guide 路径不存在**
A: `02_refiner_1080p_5steps.json` 里是 `__PREVIEW_VIDEO__` 占位符，
必须通过 `run_refiner.ps1 -PreviewVideo` 传入，脚本会自动生成实际配置。

**Q: 输出是 1904×1088 不是 1920×1088**
A: 正常。对齐裁切会去掉右侧 16 px，这是上游行为，不影响观感。
