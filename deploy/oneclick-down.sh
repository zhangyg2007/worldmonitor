#!/usr/bin/env bash
# WorldMonitor 中文商业版 — 一键停止（保留所有数据卷：redis/向量数据仍在）
# 重启：./deploy/oneclick-up.sh
set -uo pipefail
cd "$(dirname "$0")/.."
log(){ echo -e "\033[1;36m[wm]\033[0m $*"; }

log "停止: worldmonitor ais-relay redis redis-rest zh-collector wm-pgvector（保留 volume）"
docker compose -f docker-compose.yml -f docker-compose.zh.yml stop worldmonitor ais-relay redis redis-rest zh-collector wm-pgvector || true
log "完成。数据卷 redis-data / vector-data 仍保留。"
log "查看: docker ps -a | grep -E 'worldmonitor|zh-collector|wm-pgvector'"
log "重启: ./deploy/oneclick-up.sh"
