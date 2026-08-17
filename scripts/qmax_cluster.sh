#!/usr/bin/env bash
# qmax_cluster.sh — deploy bins / start-stop RPC+server (ops shell from Kimi recipe).
# Roles: MAIN=wesche-spark-9f73 WORKERA=wesche-spark-b610 WORKERB=wesche-spark-78f1
set -euo pipefail
CFG="${SSH_CONFIG:-$HOME/.brev/ssh_config}"
MAIN="${MAIN:-wesche-spark-9f73}"
A="${WORKERA:-wesche-spark-b610}"
B="${WORKERB:-wesche-spark-78f1}"
# Prefer even fabric IPs from last inventory; re-discover if empty.
FABRIC_A="${FABRIC_A:-10.10.10.8}"
FABRIC_B="${FABRIC_B:-10.10.10.2}"
REMOTE_BIN=/home/victor/work/qmax-tp3/bin
MODEL=/home/victor/models/qwen38-max-k1024-iq1s-local/Qwen3.8-2.4T-A95B-k1024-IQ1_S-Q8.gguf
PORT_RPC=50052
PORT_API=8085

ssh_h() { ssh -F "$CFG" -o BatchMode=yes -o ConnectTimeout=20 "$@"; }
scp_h() { scp -F "$CFG" -o BatchMode=yes -o ConnectTimeout=20 "$@"; }

cmd="${1:-status}"

case "$cmd" in
  dry-run)
    echo "MAIN=$MAIN A=$A B=$B FABRIC_A=$FABRIC_A FABRIC_B=$FABRIC_B"
    echo "MODEL=$MODEL BIN=$REMOTE_BIN"
    ;;
  sync-bins)
    # pull from build host A to local tmp then push — actually bins built on A
    tmp=$(mktemp -d)
    scp_h -r "$A:$REMOTE_BIN/." "$tmp/"
    for h in "$MAIN" "$A" "$B"; do
      ssh_h "$h" "mkdir -p $REMOTE_BIN"
      scp_h -r "$tmp/." "$h:$REMOTE_BIN/"
      ssh_h "$h" "chmod +x $REMOTE_BIN/* 2>/dev/null; ls -la $REMOTE_BIN | head"
    done
    rm -rf "$tmp"
    echo SYNC_OK
    ;;
  start-rpc)
    for h in "$A" "$B"; do
      ssh_h "$h" "bash -s" <<REMOTE
set -euo pipefail
export LD_LIBRARY_PATH=$REMOTE_BIN:\${LD_LIBRARY_PATH:-}
pkill -f 'rpc-server' || true
sleep 1
nohup $REMOTE_BIN/rpc-server --host 0.0.0.0 --port $PORT_RPC \
  > /home/victor/work/qmax-tp3/logs/rpc-server.log 2>&1 < /dev/null &
echo \$! > /home/victor/work/qmax-tp3/status/rpc.pid
sleep 1
pgrep -af rpc-server | head -3
REMOTE
    done
    echo RPC_STARTED
    ;;
  start-main)
    ssh_h "$MAIN" "bash -s" <<REMOTE
set -euo pipefail
export LD_LIBRARY_PATH=$REMOTE_BIN:\${LD_LIBRARY_PATH:-}
test -f $MODEL
pkill -f 'llama-server' || true
sleep 1
nohup $REMOTE_BIN/llama-server \
  -m $MODEL \
  --host 127.0.0.1 --port $PORT_API \
  -ngl 99 -c 8192 \
  --rpc ${FABRIC_A}:${PORT_RPC},${FABRIC_B}:${PORT_RPC} \
  --jinja \
  -a qwen38-max \
  > /home/victor/work/qmax-tp3/logs/llama-server.log 2>&1 < /dev/null &
echo \$! > /home/victor/work/qmax-tp3/status/server.pid
echo SERVER_DISPATCHED
REMOTE
    echo MAIN_STARTED
    ;;
  status)
    for h in "$MAIN" "$A" "$B"; do
      echo "==== $h ===="
      ssh_h "$h" "hostname; pgrep -af 'rpc-server|llama-server' | grep -v pgrep || echo none; tail -n 3 /home/victor/work/qmax-tp3/logs/*.log 2>/dev/null | tail -n 20"
    done
    ssh_h "$MAIN" "curl -sf --max-time 3 http://127.0.0.1:$PORT_API/v1/models || echo not_ready"
    ;;
  stop)
    for h in "$MAIN" "$A" "$B"; do
      ssh_h "$h" "pkill -f 'rpc-server' || true; pkill -f 'llama-server' || true; echo stopped_$h"
    done
    ;;
  *)
    echo "usage: $0 dry-run|sync-bins|start-rpc|start-main|status|stop" >&2
    exit 2
    ;;
esac
