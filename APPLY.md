# APPLY — Qwen3.8-Max on SparkInfer (TP3 + spec)

## Engine lock

**SparkInfer + patches 0001–0026 from**  
`vcruz305/kimi-k3-neuron-tp3-dgxspark-recipe`  

**Do not** use llama.cpp / ggml-rpc for this recipe.

## Base + patches

Same as Kimi recipe [APPLY.md](https://github.com/vcruz305/kimi-k3-neuron-tp3-dgxspark-recipe/blob/main/APPLY.md):

- Base: `7a9b77a043596157d74e4af376cf9f29f68ce368`
- `git am` **0001–0026** (must include **0019** capability probe and **0021–0026** specdec)
- Build: `cmake -S runtime -B build -DSPARKINFER_TP=ON -DCMAKE_CUDA_ARCHITECTURES=121`
- Targets: `kimi_k3_dist_generate` (dist+spec), plus `qwen3_gguf_generate` for loader/config smoke

## Model

```bash
export HF_XET_HIGH_PERFORMANCE=1
hf download vcruz305/Qwen3.8-2.4T-A95B-GGUF \
  --include 'Qwen3.8-2.4T-A95B-k1024-IQ1_S-Q8.gguf' \
  --local-dir /home/victor/models/qwen38-max-k1024-iq1s-local
```

Probed metadata: `general.architecture = qwen35moe`.

## Spec decoding (from recipe)

User-facing flags on dist generate (after 0024–0026):

```text
--spec-draft 8
--spec-ngram-min 1
--spec-ngram-max 8
--spec-min-occur 2
--spec-majority 2/3
```

Env:

```text
SPARKINFER_K3_DIST_HEAD_BAND=1
SPARKINFER_K3_PROJ_TOKS=8
SPARKINFER_K3_MOE_WEPS=0
SPARKINFER_K3_GRAPH=0
NCCL_NVLS_ENABLE=0
SPARKINFER_K3_PREFILL_CHUNK=16   # >= K
```

Kimi-qualified structured number **12.55 tok/s is not a Qwen claim** — re-bracket on this GGUF.

## Qwen vs Kimi path note

| Layer | Status |
|---|---|
| SparkInfer Qwen35 GGUF load (`qwen35.cpp`) | in tree |
| TP weight_plan tensor names | qwen35-oriented |
| Multi-Spark protocol + NCCL (0003–0012) | recipe |
| Spec n-gram on dist generate (0021–0026) | recipe on `kimi_k3_dist_*` |
| Qwen35 multi-Spark forward wired to dist generate | **required for this model size** |

Single Spark (~128 GB) cannot resident-hold ~265 GiB. TP3 is mandatory.

## Launch shape (ops)

Mirror `scripts/k3_cluster.sh` / `scripts/spec_draft.sh` from the Kimi recipe with `MODEL=` pointing at the Qwen GGUF and ranks on 9f73/b610/78f1 fabric IPs.
