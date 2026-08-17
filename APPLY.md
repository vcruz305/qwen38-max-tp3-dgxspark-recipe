# APPLY — Qwen3.8-Max multi-Spark

## 0. Why not SparkInfer Kimi patches?

The Kimi recipe’s `kimi_k3_dist_generate` + patches 0001–0026 target **Kimi-K3 Neuron** GGUF tensors (MLA/KDA/896 experts, K3 plan options).  
`vcruz305/Qwen3.8-2.4T-A95B-GGUF` is **`qwen35moe`**. Loading it into the Kimi binary fails closed (wrong arch / missing caps).  

This recipe keeps the **ops shell** (3 hosts, fabric, local NVMe, monitors, sixcat) and swaps the engine to **llama.cpp RPC**.

## 1. Pick quant

| File | Size | On 3×128 GB |
|---|---:|---|
| `Qwen3.8-2.4T-A95B-k1024-IQ1_S-Q8.gguf` | ~285 GB | **GO** (tight) |
| `Qwen3.8-2.4T-A95B-k1536-IQ1_S-Q8.gguf` | ~400 GB | **NO-GO** without 4th Spark / disk offload |

## 2. Free disk gates

- Main (download): ≥320 GB free  
- Workers: only runtime package (~hundreds of MB) if using RPC  

Always `findmnt -T <model_dir>` — must be local ext4, not fuse.sshfs.

## 3. Build runtime (once)

```bash
# GB10 / SM121
cmake -S llama.cpp -B build -DGGML_CUDA=ON -DGGML_RPC=ON -DCMAKE_CUDA_ARCHITECTURES=121
cmake --build build -j --target llama-cli llama-server llama-bench rpc-server
```

Ship `bin/` + all `libggml*.so*` / `libllama*.so*` to every rank. md5 match.

## 4. Download (main only)

```bash
hf download vcruz305/Qwen3.8-2.4T-A95B-GGUF \
  --include 'Qwen3.8-2.4T-A95B-k1024-IQ1_S-Q8.gguf' \
  --local-dir /home/victor/models/qwen38-max-k1024-iq1s-local
```

Repo is gated — authenticated HF token required.

## 5. Launch order

1. Start `rpc-server` on workers (fabric bind)  
2. Start `llama-server` on main with `--rpc w1:50052,w2:50052`  
3. Wait for `/health` or `/v1/models`  
4. Warmup + timed smoke  
5. sixcat-eval  

## 6. sixcat

```bash
python -m sixcat --base-url http://127.0.0.1:8085/v1 \
  --model <alias> --limit 20 --max-minutes 30 --out sixcat-qwen38-max.json
```

Thinking: follow model card (Qwen3.8-Max may force thinking — do not claim “thinking off” if the template rejects it).

## 7. Self-heal

- Detached download + build with `status/*.json`  
- Cron pollers every 5m  
- Orchestrator advances phases only on real status transitions  
- Never pkill unrelated fleet jobs (esp. leave busy Sparks alone)
