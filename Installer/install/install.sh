#!/usr/bin/env bash
# =============================================================================
# WorldMonitor 2.10.0-zh — 离线自包含 安装脚本 (Linux / macOS)
# =============================================================================
# 用法:
#   bash install/install.sh                # 完整安装
#   bash install/install.sh --skip-images  # 不导出镜像(假定已 load)
#   bash install/install.sh --status       # 只看状态
#   bash install/install.sh --down         # 停服务
#   bash install/install.sh --cleanup      # 停服务+删容器+删卷(数据!)
# =============================================================================
set -euo pipefail

PKG_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEPLOY="$PKG_ROOT/deploy"
IMAGES="$PKG_ROOT/images"
VERSION="2.10.0-zh"
COMPOSE="docker compose"

log(){ printf '\033[1;34m[WM]\033[0m %s\n' "$*"; }
err(){ printf '\033[1;31m[WM!]\033[0m %s\n' "$*" >&2; }

# 找 docker 命令
if command -v docker >/dev/null 2>&1; then DOCKER=docker
elif command -v podman >/dev/null 2>&1; then DOCKER=podman; COMPOSE="podman compose"
else err "docker 或 podman 未找到。请先安装 Docker: https://docs.docker.com/get-docker/"; exit 1; fi

log "检测 $DOCKER: $($DOCKER --version 2>&1 | head -1)"

# --- 前置检查 ---
[ -f "$DEPLOY/docker-compose.offline.yml" ] || { err "缺 deploy/docker-compose.offline.yml"; exit 1; }
[ -f "$DEPLOY/docker-compose.zh.offline.yml" ] || { err "缺 deploy/docker-compose.zh.offline.yml"; exit 1; }
[ -f "$PKG_ROOT/.env.example" ] || { err "缺 .env.example"; exit 1; }

# --- .env 检查 ---
ENV_FILE="$PKG_ROOT/.env"
if [ ! -f "$ENV_FILE" ]; then
  log ".env 不存在 — 从模板生成(占位符需人工填)"
  cp "$PKG_ROOT/.env.example" "$ENV_FILE"
  # 自动生成缺失的高随机密钥
  cd "$DEPLOY"
  if ! grep -q "REDIS_PASSWORD=^[A-Za-z0-9]" "$ENV_FILE" 2>/dev/null; then
    for key in RELAY_SHARED_SECRET REDIS_PASSWORD REDIS_TOKEN WM_SESSION_SECRET WORLDMONITOR_API_KEY VECTOR_PG_PASSWORD POSTGRES_PASSWORD; do
      cur=$(grep -E "^${key}=" "$ENV_FILE" | head -1 | cut -d= -f2-)
      if [ -z "$cur" ] || [[ "$cur" == "<REDACTED*" ]]; then
        val=$(openssl rand -hex 32 2>/dev/null || head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')
        # 行格式: KEY=  (空) 或  KEY=<REDACTED:xyz>  → 整行重写成 KEY=<32字节hex*2>
        tmp="$ENV_FILE.tmp"
        : > "$tmp"
        while IFS= read -r line; do
          case "$line" in
            "${key}="*) printf '%s=%s\n' "$key" "$val" >> "$tmp" ;;
            *)          printf '%s\n' "$line" >> "$tmp" ;;
          esac
        done < "$ENV_FILE"
        mv "$tmp" "$ENV_FILE"
      fi
    done
    rm -f "$ENV_FILE.bak"
  fi
  log "已生成 $ENV_FILE (含自动生成的密钥)"
  log "  ⚠ 检查数据源/通知 API key 是否已填(占位 <REDACTED:...>), 缺则功能降级但可启动"
fi

# --- 镜像加载 ---
SKIP=0
[ "${1:-}" = "--skip-images" ] && SKIP=1
if [ $SKIP = 0 ]; then
  log "加载离线镜像..."
  ls -lh "$IMAGES"/*.tar 2>/dev/null | awk '{print "   ", $NF, $5}'
  for t in "$IMAGES"/*.tar; do
    [ -f "$t" ] || continue
    log "   loading: $(basename "$t")"
    $DOCKER load -i "$t" >/dev/null
  done
  log "镜像加载完成"
else
  log "跳过镜像加载 (--skip-images)"
fi

# --- 状态 ---
if [ "${1:-}" = "--status" ] || [ "${1:-}" = "--down" ] || [ "${1:-}" = "--cleanup" ]; then
  cd "$DEPLOY"
  $COMPOSE -f docker-compose.offline.yml -f docker-compose.zh.offline.yml ps
  exit 0
fi

if [ "${1:-}" = "--down" ]; then
  log "停止服务(保留卷/数据)..."
  cd "$DEPLOY"
  $COMPOSE -f docker-compose.offline.yml -f docker-compose.zh.offline.yml down
  log "已停止"
  exit 0
fi

if [ "${1:-}" = "--cleanup" ]; then
  log "⚠⚠ 清理服务+容器+数据卷(数据不可恢复!)"
  read -rp "输入 YES 确认: " CONF
  [ "$CONF" = "YES" ] || { log "取消"; exit 0; }
  cd "$DEPLOY"
  $COMPOSE -f docker-compose.offline.yml -f docker-compose.zh.offline.yml down -v
  log "已清理"
  exit 0
fi

# --- 启动 ---
cd "$DEPLOY"
# 网络名: 默认网络显式命名 worldmonitor_net(zh 要 join)
log "启动栈(离线, 首次会初始化源库)..."
$COMPOSE -f docker-compose.offline.yml -f docker-compose.zh.offline.yml up -d --remove-orphans || {
  err "启动失败; 看日志: $COMPOSE logs"
  $COMPOSE -f docker-compose.offline.yml -f docker-compose.zh.offline.yml ps
  exit 1;
}

log "等待健康检查..."
for i in $(seq 1 30); do
  H=$($DOCKER ps --filter name=worldmonitor --format '{{.Status}}' 2>/dev/null)
  if echo "$H" | grep -q "healthy"; then log "   worldmonitor: $H"; break; fi
  [ $i = 30 ] && log "   worldmonitor: $H (可能还在预热)"
  sleep 5
done
$COMPOSE -f docker-compose.offline.yml -f docker-compose.zh.offline.yml ps
log "✅ 安装完成"
log "   访问: http://127.0.0.1:3000  (或你设置的 WM_PORT)"
log "   redis-rest: http://127.0.0.1:8079"
log "   zh-collector: http://127.0.0.1:8081"
log "   源库: 127.0.0.1:15432  向量库: 127.0.0.1:5433"
