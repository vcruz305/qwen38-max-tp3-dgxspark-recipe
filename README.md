# Qwen3.8-Max multi-Spark recipe (DGX Spark GB10 × 3)

**Engine: SparkInfer** (patched via the Kimi-K3 TP3/spec series). **Not llama.cpp.**

Measured bring-up of **`vcruz305/Qwen3.8-2.4T-A95B-GGUF`** (k1024 IQ1_S, ~265 GiB) on **three DGX Sparks**, using the same SparkInfer patch chain and speculative-decoding path documented in
[`kimi-k3-neuron-tp3-dgxspark-recipe`](https://github.com/vcruz305/kimi-k3-neuron-tp3-dgxspark-recipe) (patches **0001–0026**, including `--spec-draft`).

## Model under test

| | |
|---|---|
| Model | **Qwen3.8-Max** (2.4T MoE / 95B active) |
| GGUF | `Qwen3.8-2.4T-A95B-k1024-IQ1_S-Q8.gguf` |
| Arch metadata | **`qwen35moe`** |
| k | 1024 routed FFN width (50% keep); shared expert full width |
| Rejected | k1536 (~373 GiB) on 3×128 GB |

## Engine

| | |
|---|---|
| Runtime | SparkInfer (`sparkinfer-k3`) |
| Patches | Recipe series **0001–0026** (TP3 + pin-load + serve + **specdec 0021–0026**) |
| Spec profile (qualified on Kimi; re-measure on Qwen) | `--spec-draft 8 --spec-ngram-min 1 --spec-ngram-max 8 --spec-min-occur 2 --spec-majority 2/3` with `SPARKINFER_K3_DIST_HEAD_BAND=1`, `SPARKINFER_K3_PROJ_TOKS=8` |
| Single-node Qwen loader in tree | `qwen3_gguf_generate` / `models/qwen35.cpp` |
| Multi-Spark binary | Dist generate path from recipe (`kimi_k3_dist_generate` lineage) adapted for Qwen35 weights |

**Not used:** llama.cpp, RPC servers, llama-server.

## Ops (from Kimi recipe)

- Local NVMe GGUF on every rank (no SSHFS)
- Fabric IPs for NCCL/coord (not brev gateway)
- `k3_cluster.sh`-style lifecycle: sync **dist only**, never copy weights via helper
- Detached long jobs + status files + sixcat-eval receipts

## Topology (3 Sparks)

```text
coordinator  rank0  listen 0.0.0.0:29500   Spark 9f73
compute-a    rank1  --coord <rank0_fabric>:29500
compute-b    rank2  --coord <rank0_fabric>:29500
```

## Scoreboard

| Metric | Value | Notes |
|---|---:|---|
| Decode tok/s (best SparkInfer+spec) | **TBD** | live receipt only |
| Baseline (spec off) | TBD | |
| sixcat overall | TBD | |

## Quickstart (target)

```bash
# After patches 0001-0026 applied and dist/ deployed to all ranks:
export MODEL=/home/victor/models/qwen38-max-k1024-iq1s-local/Qwen3.8-2.4T-A95B-k1024-IQ1_S-Q8.gguf
export SPEC_K=8
export SPARKINFER_K3_DIST_HEAD_BAND=1
export SPARKINFER_K3_PROJ_TOKS=8
export SPARKINFER_K3_MOE_WEPS=0
export SPARKINFER_K3_GRAPH=0
export NCCL_NVLS_ENABLE=0
# coordinator + peers via scripts/qmax_sparkinfer_cluster.sh start
```

See [APPLY.md](APPLY.md).

## License

MIT for recipe scripts/docs. Model: Qwen card terms.
