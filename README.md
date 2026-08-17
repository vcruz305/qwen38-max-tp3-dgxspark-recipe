# Qwen3.8-Max multi-Spark recipe (DGX Spark GB10 × 3)

Measured bring-up of **`vcruz305/Qwen3.8-2.4T-A95B-GGUF`** (k1024 IQ1_S, ~285 GB) across **three DGX Sparks**, ops-patterned after
[`kimi-k3-neuron-tp3-dgxspark-recipe`](https://github.com/vcruz305/kimi-k3-neuron-tp3-dgxspark-recipe).

## Honest scope

| | |
|---|---|
| Model | Qwen3.8-Max · arch **`qwen35moe`** · GGUF IQ1_S k1024 |
| Not this | SparkInfer `kimi_k3_dist_generate` (Kimi-K3 arch-locked; patches 0001–0026 do not load qwen35moe) |
| Engine | **llama.cpp CUDA + RPC** layer-split across 3× GB10 (historical multi-Spark path for non-Kimi GGUF) |
| Fleet | 3 idle Wesche Sparks: **9f73** (main), **b610** + **78f1** (RPC workers). Leave busy nodes alone. |
| Quant rejected | k1536 IQ1_S (~400 GB) — too large for 3×~128 GB unified |

Ops we reuse from the Kimi TP3 recipe: local NVMe weights (no SSHFS), fabric IPs (not gateway), detached long jobs + status files, checksummed runtime deploy, multi-prompt hygiene, sixcat-eval receipts.

## Scoreboard (fill from live receipts)

| Metric | Value | Notes |
|---|---:|---|
| Decode tok/s (best) | **TBD** | `completion_tokens / wall`, thinking per model card |
| Prefill | TBD | |
| sixcat overall | TBD | `vcruz305/sixcat-eval` |
| sixcat knowledge/math/truth/instruct/code/tools | TBD | |

## Topology

```text
spark-9f73   MAIN   llama-server  --rpc b610:50052,78f1:50052
spark-b610   RPC    rpc-server --host 0.0.0.0 --port 50052
spark-78f1   RPC    rpc-server --host 0.0.0.0 --port 50052
Fabric (discover live; prefer enP2p* .even):
  9f73 10.10.10.4   b610 10.10.10.8   78f1 10.10.10.2
```

Weights live on **main only** for RPC (workers hold remote tensors). Path:

```text
/home/victor/models/qwen38-max-k1024-iq1s-local/Qwen3.8-2.4T-A95B-k1024-IQ1_S-Q8.gguf
```

Runtime package: `/home/victor/work/qmax-tp3/bin/{llama-server,llama-cli,llama-bench,rpc-server,lib*.so*}`

## Quickstart (after download + build)

```bash
# on each host after bin deploy
export LD_LIBRARY_PATH=/home/victor/work/qmax-tp3/bin:$LD_LIBRARY_PATH

# workers
./bin/rpc-server --host 0.0.0.0 --port 50052

# main
./bin/llama-server \
  -m /home/victor/models/qwen38-max-k1024-iq1s-local/Qwen3.8-2.4T-A95B-k1024-IQ1_S-Q8.gguf \
  --host 127.0.0.1 --port 8085 \
  -ngl 99 -c 8192 -n 128 \
  --rpc 10.10.10.8:50052,10.10.10.2:50052 \
  --jinja
```

Exact flags and measured numbers land in `docs/SPEED-RESULTS.md` and `docs/SIXCAT.md` after the first sealed run.

## Monitors

Remote status: `/home/victor/work/qmax-tp3/status/`  
Local scratch: `C:/Users/Vic/k3-thunder/.scratch/qmax-tp3/STATUS.md`  
Hermes crons: `qmax-download-watch`, `qmax-build-watch`, `qmax-phase-orchestrator`

## License

MIT for recipe scripts/docs. Model weights follow Qwen / HF card terms.
