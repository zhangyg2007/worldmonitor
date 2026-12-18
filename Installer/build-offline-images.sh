#!/usr/bin/env bash
# =============================================================================
# WorldMonitor 离线包镜像构建脚本 (在有这套镜像的构建机上跑)
#
# 为什么: Installer/images/*.tar 未提交进 git —— 5 个 tar 超过 GitHub 100MB
#        单文件上限 (公开仓库无 LFS)。git clone 下来后, 用本脚本重生成镜像 tar,
#        再跑 install/install.sh 即可完整离线装机。
#
# 前置: 构建机上需已有以下镜像(或能从 registry 拉取):
#   worldmonitor:2.10.0-zh / worldmonitor-ais-relay:2.10.0-zh /
#   worldmonitor-redis-rest:2.10.0-zh / zhh/zh-collector:2.10.0-zh /
#   pgvector/pgvector:pg16 / postgres:16 / redis:7-alpine
#
# 用法: bash Installer/build-offline-images.sh
# 产物: Installer/images/wm-*.tar  (7 个, 共 ~790MB, 全部 amd64)
set -euo pipefail
cd "$(dirname "$0")"
OUT=images
mkdir -p "$OUT"

log(){ printf '\033[1;34m[IMG]\033[0m %s\n' "$*"; }

# 镜像 tag → 输出文件名
PAIRS=(
  "worldmonitor:2.10.0-zh|wm-worldmonitor-2.10.0-zh-linux-amd64.tar"
  "worldmonitor-ais-relay:2.10.0-zh|wm-ais-relay-2.10.0-zh-linux-amd64.tar"
  "worldmonitor-redis-rest:2.10.0-zh|wm-redis-rest-2.10.0-zh-linux-amd64.tar"
  "zhh/zh-collector:2.10.0-zh|wm-zh-collector-2.10.0-zh-linux-amd64.tar"
  "pgvector/pgvector:pg16|wm-pgvector-pg16-amd64.tar"
  "postgres:16|wm-postgres-src-16-amd64.tar"
  "redis:7-alpine|wm-redis-7-alpine-amd64.tar"
)

miss=()
for p in "${PAIRS[@]}"; do
  img="${p%%|*}"; tar="${p##*|}"
  if docker image inspect "$img" >/dev/null 2>&1; then
    log "save $img → $OUT/$tar"
    docker save "$img" -o "$OUT/$tar"
  else
    log "  !! 找不到镜像 $img, 跳过 (先 docker pull 或本地 build)"
    miss+=("$img")
  fi
done

log "---- 产物 ----"
ls -lh "$OUT"/*.tar 2>/dev/null | awk '{print "   "$5"  "$NF}'

if [ "${#miss[@]}" -gt 0 ]; then
  echo
  echo "缺失镜像: ${miss[*]}"
  echo "  补拉: docker pull ${miss[*]}; 或在本机按 Dockerfile* 重新 build 后再跑本脚本"
  exit 1
fi
log "完成。接下来: bash install/install.sh"
