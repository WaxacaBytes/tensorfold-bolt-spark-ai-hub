# TensorFold Bolt engine for Spark AI Hub

TensorFold's Zig engine (`tensorfold-native`) with the libbolt backend for **NVIDIA Nemotron 3.5 Bolt 74B-A9B 24GB**
on the NVIDIA DGX Spark (aarch64, GB10 sm_121), as a pre-built image for [Spark AI Hub](https://github.com/WaxacaBytes/spark-ai-hub).

It is the engine of [Mia's AI Lab's single-Spark recipe](https://github.com/MiaAI-Lab/Nemotron-3.5-Bolt-TensorFold-DGX-Spark),
built exactly as their `scripts/prepare.sh` builds it, at their commit `6b064a3` (2026-11-01): NVIDIA's PyTorch 26.07
container, Zig 0.17.0, [TensorFold](https://github.com/ashhart/TensorFold) v1.1.6 (`eea9dc9`) with their Bolt
registration patch and libbolt, `libtfvideo.so` over FFmpeg 9.0.2 (video input), libjpeg-turbo (pictures) and
`libtfgrammar.so` built from the xgrammar release the tree pins (structured output, forced tool calls). Their last
published image is the TensorFold 1.0.12 build; this repo builds the current one once, in CI, so the Hub's recipe
pulls it.

| Tag | |
|---|---|
| `zig-eea9dc9-4425be0c2259` | the tag their `scripts/config.sh` computes for this build (TensorFold commit + hash of the patches, engine and Dockerfile) |
| `latest` | the newest build from `main` |

**No weights in this image.** The Hub recipe mounts `nvidia/NVIDIA-Nemotron-3.5-Bolt-74B-A9B-24GB` and its LiLiCorr
drafter from its Repos store.

## Licenses

TensorFold is Apache-2.0; Mia's patches, libbolt and scripts are MIT. Their LICENSE and NOTICE files are in the image at
`/opt/tensorfold/share/doc/tensorfold/`. The base image is NVIDIA's PyTorch container, under NVIDIA's container license.
