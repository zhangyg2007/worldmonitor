#!/usr/bin/env bash
# =============================================================================
# WorldMonitor 中文商业版 — 一键部署脚本
#
# 目标栈（全容器，compose 编排）：
#   worldmonitor          主应用          :3000
#   worldmonitor-ais-relay AIS 中继       :3004
#   worldmonitor-redis     缓存           （内网）
#   worldmonitor-redis-rest REST 网关     :8079
#   wm-pgvector            RAG 向量库     :5433  (pg16+pgvector, 命名卷 vector-data)
#   zh-collector           采集/背调/RAG  :8081  (zhh/zh-collector:0.4)
#
# 外部依赖（宿主侧，本机已在跑）：
#   postgres 容器（源库 wm 库/wm schema）     :5432
#   ollama（qwen3.8:27b + bge-m3）            :11434
#
# 用法：
#   ./deploy/oneclick-up.sh                   # 启动/更新+校验（复用已有镜像, 推荐）
#   ./deploy/oneclick-up.sh --rebuild         # 强制重建两个自建镜像后再起
#   ./deploy/oneclick-up.sh --ingest 贵州茅台 # 顺带把该公司灌进 RAG 向量库
#   ./deploy/oneclick-down.sh                 # 停止（保留所有数据卷）
#
# 幂等 & 数据保全策略：
#   - 已存在、healthy、有数据且已挂命名卷 → 保留
#   - 已存在但未挂命名卷（旧手动 docker run）→ 自动迁移 pgdata 到 named volume 再让 compose 接管
#   - 不存在 → 全新创建，initdb 自动建表
#   - schema 均 CREATE ... IF NOT EXISTS，可重复
set -euo pipefail
cd "$(dirname "$0")/.."
MAIN=docker-compose.yml
ZH=docker-compose.zh.yml
C="docker compose -f $MAIN -f $ZH"

log(){ echo -e "\033[1;36m[wm]\033[0m $*"; }
err(){ echo -e "\033[1;31m[wm][ERR]\033[0m $*" >&2; }
die(){ err "$*"; exit 1; }

# ---- 0. 解析参数 ----
INGEST=""; REBUILD=0
while [ $# -gt 0 ]; do
  case "$1" in
    --ingest)  INGEST="${2:-}"; [ -n "$INGEST" ] || die "用法: $0 --ingest 公司名"; shift 2;;
    --rebuild) REBUILD=1; shift;;
    -h|--help) sed -n '2,24p' "$0" | sed 's/^# \{0,1\}//'; exit 0;;
    *) die "未知参数: $1（支持 --ingest 公司名 / --rebuild）";;
  esac
done
BUILD=""; [ "$REBUILD" = "1" ] && BUILD="--build"

# ---- 1. 前置检查 ----
command -v docker >/dev/null || die "未找到 docker"
docker info >/dev/null 2>&1 || die "docker daemon 不可用"
[ -f .env ] || die "缺少 .env"
for k in REDIS_PASSWORD REDIS_TOKEN WM_SESSION_SECRET RELAY_SHARED_SECRET VECTOR_PG_PASSWORD; do
  grep -qE "^${k}=.+" .env || die ".env 缺 ${k}（生成: openssl rand -hex 24, 追加到 .env）"
done
docker ps --format '{{.Names}}' | grep -qx postgres || die "源库容器 postgres 未在跑"
log "前置检查 OK (docker / .env / 源库)"

# ---- 2. wm-pgvector 状态判定 & 必要迁移 ----
VP_STATE=""
if docker ps --format '{{.Names}}' | grep -qx wm-pgvector; then
  HS=$(docker inspect wm-pgvector --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' 2>/dev/null || echo "unknown")
  if docker exec wm-pgvector pg_isready -U postgres -d wm >/dev/null 2>&1 2>/dev/null; then
    N=$(docker exec wm-pgvector psql -U postgres -d wm -tAc 'select count(*) from company_embeddings' 2>/dev/null || echo 0)
    NVOL=$(docker inspect wm-pgvector --format '{{.Name}}' | tr -d '/')
    # 是否已挂 compose 约定的命名卷 (worldmonitor_vector-data)
    HAS_VOL=0
    docker inspect wm-pgvector --format '{{json .Mounts}}' 2>/dev/null | grep -qE 'vector-data' && HAS_VOL=1 || true
    if [ "$HAS_VOL" = "1" ]; then
      VP_STATE="ok"
      log "wm-pgvector 已就绪 (${N} 行向量, 命名卷 vector-data) → 不动"
    else
      VP_STATE="migrate"
      log "wm-pgvector 已存在但未挂命名卷（${N} 行向量, 匿名卷）→ 自动迁移到 named vector-data"
    fi
  else
    VP_STATE="broken"
    log "wm-pgvector 容器在跑但不健康/无 company_embeddings 表 → 将由 compose 接管重建"
    docker rm -f wm-pgvector >/dev/null 2>&1 || true
  fi
else
  VP_STATE="fresh"
fi

if [ "$VP_STATE" = "migrate" ]; then
  # ---- 迁移: 旧匿名卷容器 → 命名卷 vector-data (数据-only dump, 无 DDL 冲突) ----
  BAK="/tmp/wm-vector-migrate-$$.sql"
  log "  (1/5) 从旧容器 dump 数据 ..."
  docker exec wm-pgvector pg_dump -U postgres -d wm --data-only --no-owner -t company_embeddings > "$BAK" \
    || die "pg_dump 失败"
  T="wm-pgvector-tmp"
  PW_FILE=$(mktemp)
  echo "POSTGRES_PASSWORD=***" > "$PW_FILE"
  pw=$(grep '^VECTOR_PG_PASSWORD=' .env | cut -d= -f2-)
  log "  (2/5) 在命名卷 vector-data 上起临时容器(initdb 自动建 schema)..."
  docker rm -f "$T" >/dev/null 2>&1 || true
  docker run -d --name "$T" \
    -e "POSTGRES_DB=wm" -e "POSTGRES_PASSWORD=$pw" \
    -v worldmonitor_vector-data:/var/lib/postgresql/data \
    -v "$(pwd)/deploy/rag/001_vector_schema.sql:/docker-entrypoint-initdb.d/001_vector_schema.sql:ro" \
    docker.m.daocloud.io/pgvector/pgvector:pg16 >/dev/null
  for i in $(seq 1 45); do
    docker exec "$T" pg_isready -U postgres -d wm >/dev/null 2>&1 && break
    sleep 2
  done
  docker exec "$T" pg_isready -U postgres -d wm >/dev/null 2>&1 || die "迁移临时容器未就绪"
  log "  (3/5) 灌入数据 ..."
  docker exec -i "$T" psql -U postgres -d wm --single-transaction < "$BAK" >/dev/null 2>&1 \
    || { err "灌入有报错, 可能唯一键冲突(已恢复过), 跳过"; }
  N=$(docker exec "$T" psql -U postgres -d wm -tAc 'select count(*) from company_embeddings' || echo 0)
  [ "${N:-0}" -gt 0 ] || die "迁移后向量库为空"
  log "  (4/5) 移除旧容器 ..."
  docker rm -f wm-pgvector >/dev/null 2>&1 || true
  log "  (5/5) 清理临时容器(数据已落命名卷)..."
  docker rm -f "$T" >/dev/null 2>&1 || true
  rm -f "$BAK" "$PW_FILE"
  log "迁移完成: 向量已入命名卷 vector-data (${N} 行)"
fi

# ---- 3. 启动 ----
log "启动全栈 (6 容器)"
docker compose -f "$MAIN" -f "$ZH" up -d $BUILD
# 等健康
log "等待 6 容器就绪（最多 60s）..."
for i in $(seq 1 30); do
  N_OK=$(docker ps --format '{{.Names}}' | grep -cE '^worldmonitor$|^worldmonitor-ais-relay$|^worldmonitor-redis$|^worldmonitor-redis-rest$|^wm-pgvector$|^zh-collector$' 2>/dev/null || echo 0)
  if [ "$N_OK" -ge 6 ]; then break; fi
  sleep 2
done
log "已运行: $(docker ps --format '{{.Names}}' | grep -cE 'worldmonitor(-ais-relay|-redis|-redis-rest)?$|zh-collector|wm-pgvector' 2>/dev/null || echo 0)/6"

# ---- 3b. 强制对齐 wm-pgvector 角色密码到 .env (幂等, 消除初始化时写入的旧密码漂移) ----
# 说明: 若容器 cluster 里 postgres 角色密码 != .env 的 VECTOR_PG_PASSWORD (例如首次 initdb
#       用的是旧值), zh-collector 用 .env 连接会 FATAL password authentication failed.
#       initdb 只在空数据目录时执行, 之后改 POSTGRES_PASSWORD 不会改角色密码, 所以这里
#       每次部署都显式 ALTER ROLE, 以 .env 为准.
VPW=$(grep '^VECTOR_PG_PASSWORD=' .env | cut -d= -f2-)
# 经本地 socket(peer 认证)连入——连不上不需要密码, 规避密码漂移阻塞
if docker exec -e NPW="$VPW" wm-pgvector sh -c \
    "psql -U postgres -d wm -c \"ALTER ROLE postgres PASSWORD '\$NPW';\"" >/dev/null 2>&1; then
  log "  OK   wm-pgvector 角色密码已对齐 .env"
else
  err "  WARN wm-pgvector 角色密码对齐失败（.env 的 VECTOR_PG_PASSWORD 未生效，可手动: docker exec wm-pgvector psql -U postgres -c 'ALTER ROLE postgres PASSWORD ...'）"
fi

# ---- 4. 健康校验 ----
log "健康校验"
ok=1
h(){ local n=$1 u=$2 e=$3; local c; c=$(curl -s -o /dev/null -w '%{http_code}' --max-time 8 "$u" || echo 000);
  if [ "$c" = "$e" ]; then log "  OK   $n ($c)"; else ok=0; err "  FAIL $n ($c 期望 $e)"; fi; }
h "worldmonitor  :3000" "http://127.0.0.1:3000/" 200
c=$(curl -s -o /dev/null -w '%{http_code}' --max-time 8 http://127.0.0.1:8079/ || echo 000)
[ "$c" = "000" ] && { ok=0; err "  FAIL redis-rest :8079 不通"; } || log "  OK   redis-rest :8079 ($c)"
h "zh-collector  :8081" "http://127.0.0.1:8081/api/health" 200
docker exec wm-pgvector pg_isready -U postgres -d wm >/dev/null 2>&1 && log "  OK   wm-pgvector :5433 (pg_isready)" || { ok=0; err "  FAIL wm-pgvector"; }

# 源库连通
docker exec postgres psql -U postgres -d wm -tAc "select count(*) from wm.bg_reports" >/dev/null 2>&1 \
  && log "  OK   源库 wm.wm.bg_reports 可达" || { ok=0; err "  FAIL 源库 wm.bg_reports 不可达"; }

# ---- 5. RAG 通道冒烟 ----
log "RAG 检索冒烟"
curl -s --max-time 120 "http://127.0.0.1:8081/api/search?query=%E7%99%BD%E9%85%92&topk=1" | head -c 240; echo
log "向量总数: $(docker exec wm-pgvector psql -U postgres -d wm -tAc 'SELECT count(*) FROM company_embeddings' 2>/dev/null || echo '?')"

# ---- 6. 可选灌库 ----
if [ -n "$INGEST" ]; then
  log "RAG 灌库: $INGEST (scope=all, 可能数分钟)"
  curl -s --max-time 1800 -X POST "http://127.0.0.1:8081/api/embed/ingest" \
    -G --data-urlencode "company=$INGEST" --data-urlencode "scope=all" | head -c 300; echo
fi

# ---- 7. 汇总 ----
log "---- 容器状态 ----"
docker ps --format '  {{.Names}}\t{{.Status}}' | grep -E 'worldmonitor|zh-collector|wm-pgvector'
if [ "$ok" -eq 1 ]; then
  log "═══ 一键部署完成 ✓ ═══"
  log "  主站      http://127.0.0.1:3000/"
  log "  RAG 检索  curl 'http://127.0.0.1:8081/api/search?query=<关键词>&topk=5'"
  log "  RAG 灌库  curl -X POST 'http://127.0.0.1:8081/api/embed/ingest' -G --data-urlencode 'company=<公司名>' --data-urlencode 'scope=all'"
  log "  停机      ./deploy/oneclick-down.sh（数据卷保留）"
else
  die "部分组件未通过健康校验（排查: docker logs <name> --tail 50）"
fi
