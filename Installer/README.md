# WorldMonitor 2.10.0-zh — 离线自包含部署包

> 版本 **2.10.0-zh** · 构建镜像 `363174fe5f07` · 含 C 方案（RSS 不可达源 kill-switch）+ 中文商务面板 + 背调报告引擎 + RAG 向量检索
> 适用平台: **Linux (amd64) · macOS (amd64) · Windows (amd64, Docker Desktop)**
> 完全离线: 7 个容器镜像 `docker save` 成本地 tar, 装机机 **无需外网** 即可启动整套栈
>
> ⚠ **git clone 用户注意**: `images/` 中 5 个 tar 超过 GitHub **100MB 单文件上限**,
> 故 **不入库** (见 .gitignore)。仓库里只保留 2 个小 tar + 完整构建脚本。
> `git clone` 后需先用 `bash build-offline-images.sh` 在有镜像的构建机上补齐 5 个大 tar
> (脚本只做 `docker save`, 不联网拉镜像), 再跑 `install/install.sh`。
> 本机 (构建机) 的 `Installer/images/` 是完整的, 可直接一键迁移。

---

## 1. 包内容

```
Installer/
├── README.md                    # 本文档
├── .env.example                 # 全量环境变量模板(86 变量, 密钥占位化, 无真实密钥)
├── MANIFEST.json                # 版本清单: 镜像 digest, 文件大小, 服务端口
├── images/                      # 7 个 docker 镜像 tar (amd64, 共 ~790 MB)
│                                #   ⚠ 5 个 >100MB 的不入 git; 用 build-offline-images.sh 重生成
│   ├── wm-worldmonitor-2.10.0-zh-linux-amd64.tar     (145 MB, 主应用 :3000)
│   ├── wm-ais-relay-2.10.0-zh-linux-amd64.tar        (105 MB, RSS/GNews/LLM 反代 :3004)
│   ├── wm-redis-rest-2.10.0-zh-linux-amd64.tar       (61 MB, redis REST API :8079)
│   ├── wm-zh-collector-2.10.0-zh-linux-amd64.tar     (149 MB, 三源采集+背调+RAG :8081)
│   ├── wm-pgvector-pg16-amd64.tar                     (155 MB, 向量库 :5433)
│   ├── wm-postgres-src-16-amd64.tar                   (159 MB, 源库 :15432)
│   ├── wm-redis-7-alpine-amd64.tar                    (17 MB, 缓存 :6379 内)
├── deploy/
│   ├── docker-compose.offline.yml    # 主栈 7 服务 (离线版, image-only, 无 build, 含源库/向量库)
│   ├── docker-compose.zh.offline.yml # zh-collector 服务 (离线版)
│   └── sql/
│       ├── wm-source.sql             # 源库全量 dump (wm 库/wm schema/6 表/78k 新闻, 32 MB, initdb 自动灌入)
│       └── wm-vector.sql             # 向量库 dump (company_embeddings 34 行, 483 KB, initdb 自动灌入)
├── install/
│   ├── install.sh               # bash 一键安装/启停/清理 (Linux/macOS)
│   └── install.ps1              # PowerShell 一键安装/启停/清理 (Windows)
└── build-offline-images.sh      # 重生成 7 个镜像 tar (docker save, 无需联网)
```

## 2. 架构总览

```
                    ┌─────────────────────────────────────────────┐
                    │  Browser                                    │
                    │  http://127.0.0.1:3000  (worldmonitor 主站) │
                    └──────────────────┬──────────────────────────┘
                                       │
┌──────────────────────────────────────▼──────────────────────────────────────┐
│                       docker 网络: worldmonitor_net                          │
│                                                                            │
│  ┌──────────┐  ┌──────────┐  ┌──────────────┐  ┌──────────┐  ┌──────────┐ │
│  │world-    │  │ais-relay │  │zh-collector  │  │redis-    │  │redis     │ │
│  │monitor   │  │:3004     │  │:8081         │  │rest:8079 │  │:6379     │ │
│  │:3000     │  │(LLM proxy│  │(三源采集+     │  │(REST API │  │(cache)   │ │
│  │(nginx+   │  │ RSS proxy│  │ 背调报告+     │  │ + 认证)  │  │          │ │
│  │ sidecar) │  │          │  │ RAG 向量)    │  │          │  │          │ │
│  └────┬─────┘  └────┬─────┘  └──┬────┬─────┘  └──────────┘  └──────────┘ │
│       │             │           │    │                                       │
│       │        ┌────┘  ┌───────┘    │                                       │
│       │        │       │            │                                       │
│       │     (宿主 LLM)(宿主 ollama)                                     │
│       │              │            │                                        │
│       └──────────────┴─────┐      │                                       │
│                            ▼      ▼                                        │
│               ┌─────────┐  ┌─────────────┐                                │
│               │postgres │  │wm-pgvector  │                                │
│               │src :15432│  │:5433        │                                │
│               │wm schema │  │company_     │                                │
│               │15432/6表 │  │embeddings   │                                │
│               │78k rows  │  │34 rows      │                                │
│               └─────────┘  └─────────────┘                                │
└────────────────────────────────────────────────────────────────────────────┘
                          宿主外部依赖
              ┌────────────────────────────────────┐
              │ ollama  http://<host_ip>:11434/v1  │
              │ qwen3.8:27b  (背调报告 LLM)         │
              │ bge-m3       (RAG embed, 1024 维)   │
              │ (可选; 不装则 LLM/RAG 功能降级)     │
              └────────────────────────────────────┘
```

## 3. 系统要求

| 项 | 要求 |
|----|------|
| CPU | x86_64 (amd64); ARM 需 Rosetta/QEMU, 未验证 |
| RAM | 最低 **16 GB**, 推荐 32 GB (worldmonitor 前端 + 6 容器 + 源库 + 向量库) |
| 磁盘 | 最低 **20 GB 可用** (镜像 ~1.1 GB + 数据卷 + docker overlay2) |
| Docker | Engine **20.10.24+** (需 `host-gateway`), 带 Compose v2 |
| 外部 | (可选) ollama + qwen3.8:27b + bge-m3, 用于背调报告 LLM 与 RAG embed |
| 网络 | 启动期间**零外网要求** (6 镜像全离线); 数据源采集另需外网可达 |

## 4. 一键安装

### 4.1 Linux / macOS

```bash
# 1) 把整个 Installer/ 目录解压/拷到目标机 (例如 /opt/worldmonitor)
# 2) 运行安装脚本 (它会自动 .env 生成/填密钥/加载镜像/起栈)
cd Installer
bash install/install.sh
```

脚本做这些事:
1. 检测 docker/podman
2. 若无 `.env`, 从 `.env.example` 复制, 自动生成 7 个高随机密钥 (`RELAY_SHARED_SECRET` / `REDIS_PASSWORD` / `REDIS_TOKEN` / `WM_SESSION_SECRET` / `WORLDMONITOR_API_KEY` / `VECTOR_PG_PASSWORD` / `POSTGRES_PASSWORD`), 其他占位符 (`<REDACTED:...>`) 留人工填
3. `docker load` 8 个镜像 tar
4. `docker compose -f docker-compose.offline.yml -f docker-compose.zh.offline.yml up -d`
5. 轮询 `worldmonitor:healthy`, 最后打印各服务地址

> 若你想**自己写 .env**, 脚本检测到 `.env` 已存在就直接跳过生成, 用你写的。

### 4.2 Windows (Docker Desktop)

```powershell
# PowerShell (管理员或普通用户均可)
cd Installer
powershell -ExecutionPolicy Bypass -File install\install.ps1
```

### 4.3 手动安装 (不跑脚本)

```bash
cd Installer
cp .env.example .env       # 然后编辑 .env, 把 <REDACTED:...> 占位填上
# 8 个镜像 tar 逐个 load
for t in images/*.tar; do docker load -i "$t"; done
# 起栈 (首次启动会 psql 初始化源库, 约 30-90s)
cd deploy
docker compose -f docker-compose.offline.yml -f docker-compose.zh.offline.yml up -d
docker compose -f docker-compose.offline.yml -f docker-compose.zh.offline.yml ps
```

## 5. 日常运维

```bash
cd Installer/deploy
ALIAS="docker compose -f docker-compose.offline.yml -f docker-compose.zh.offline.yml"

# 看状态
$ALIAS ps

# 看日志 (主应用)
$ALIAS logs -f worldmonitor

# 看日志 (三源采集)
$ALIAS logs -f zh-collector

# 重启单个服务
$ALIAS restart zh-collector

# 停 (保留数据)
$ALIAS down

# 清理 (连数据卷一起删, 数据不可恢复!)
bash ../install/install.sh --cleanup
# 或
powershell -ExecutionPolicy Bypass -File ../install/install.ps1 -Action cleanup

# 升级镜像 (有外网时)
docker pull worldmonitor:2.10.0-zh && $ALIAS up -d worldmonitor
```

## 6. 端口清单

| 端口 | 服务 | 用途 | 备注 |
|------|------|------|------|
| 3000 | worldmonitor | 主站 (浏览器入口) | 必开 |
| 3004 | ais-relay | RSS/GNews/LLM 反代 | 前端内部调用, 可不开外 |
| 8079 | redis-rest | Redis REST API + 认证 | 调试/外部工具 |
| 8081 | zh-collector | 三源采集/背调报告/RAG API | 后台任务, 可不开外 |
| 5433 | wm-pgvector | 向量库 (company_embeddings) | 应用内部 |
| 15432 | postgres-src | 源库 (wm 库/wm schema/6 表) | 应用内部 |
| 6379 | redis | 缓存 (bind 127.0.0.1) | 仅本机 |
| 11434 | ollama (宿主) | LLM + embed | 外部依赖, 可选 |

## 7. 数据与备份

- **源库**: `Installer/db/wm-source.sql` (32 MB) 是首次灌入的数据源; 运行时数据在卷 `wm-src-data` (postgres 16, `wm` 库 `wm` schema 6 表). 备份: `docker exec wm-postgres-src pg_dump -U postgres -d wm -f wm-source-live.sql`
- **向量库**: `Installer/db/wm-vector.sql` (483 KB) 是 34 行初始向量数据; 运行时在卷 `vector-data`. 备份: `docker exec wm-pgvector pg_dump -U postgres -d wm -f wm-vector-live.sql`
- **Redis**: 数据全内存缓存, 无需持久化 (容器重启后三源采集会重新拉取)
- **zh-collector 容器**: 无宿主卷, 所有状态走源库/向量库

## 8. 回退与迁移

| 场景 | 操作 |
|------|------|
| 回退 RSS kill-switch | `.env` 把 `RSS_DROP_UNREACHABLE=` 清空 → `docker compose build worldmonitor` 重建 (需有外网拉 base) |
| 换 LLM | 改 `zh-collector` 环境变量 `LLM_API_URL` / `LLM_MODEL`, `$ALIAS up -d zh-collector` |
| 迁移到另一台机 | 整目录拷走 + `docker save` 4 个自建镜像 + 源库/向量库 `pg_dump` + 旧 `.env` |
| 完全卸载 | `install.sh --cleanup` (或 `install.ps1 -Action cleanup`) |

## 9. 故障排查

| 症状 | 排查 |
|------|------|
| worldmonitor 不 healthy | `$ALIAS logs worldmonitor` 看 sidecar; 确认 `RELAY_SHARED_SECRET` / `REDIS_PASSWORD` / `WM_SESSION_SECRET` 三者非空 |
| 主站 :3000 打开 502 | `$ALIAS ps` 看 sidecar 是否起; 看 nginx 日志 |
| 三源新闻采不到 | `$ALIAS logs zh-collector`; 确认数据源网络可达 (需外网); 看 `PG_HOST` 是否正确 (本包默认 `postgres-src`) |
| 背调报告不出 | `$ALIAS logs zh-collector` 看 ollama 调用; 确认宿主 ollama 起 + qwen3.8:27b 模型已拉 |
| RAG 检索没结果 | `$ALIAS exec wm-pgvector psql -U postgres -d wm -c "SELECT count(*) FROM company_embeddings"`; 确认 bge-m3 模型 (ollama) |
| 中文面板变英文 | 确认 `VITE_VARIANT` 与 locale; 重建镜像 (locale 是静态 import 进 bundle) |
| 容器起不来 (image 404) | 镜像 tar 没 load 全, 重跑 `docker load -i images/*.tar` |
| source DB 初始化卡住 | `$ALIAS logs postgres-src`; 看 `wm-source.sql` 是否完整 (32 MB) |
| 端口被占 | 改 `docker-compose.offline.yml` 的 `ports` 左边 (如 `13000:3000`), `.env` 同键也要改 |

## 10. 安全说明

- 本包 `.env.example` **不含任何真实密钥** — 所有密钥类变量都是占位 `<REDACTED:...>`
- 安装脚本自动生成 7 个高随机密钥 (openssl rand)
- 源库密码 `POSTGRES_PASSWORD`, 向量库密码 `VECTOR_PG_PASSWORD` 都走 `.env`, 不要硬编码
- 端口默认 bind `0.0.0.0` 方便远程, 生产环境改成 `127.0.0.1:` 前缀只本地
- 容器内 supervisord 跑 sidecar, 没有 root shell 暴露; nginx 仅暴露 3000/3004

## 11. 兼容性说明

- **ARM (Apple Silicon / Graviton)**: 镜像全部 amd64, 需 Rosetta/QEMU, 未验证; 建议先用 x86 开发机
- **Docker < 20.10.24**: 不支持 `host-gateway`, 会把 PG_HOST 改死到 `host.docker.internal`, 需手动改 compose
- **Kubernetes**: 本包不直接支持 K8s; 镜像 tag `2.10.0-zh` 可被 K8s 部署引用, 但 compose 文件需自行翻译成 manifest

## 12. 版本与构建信息

| 字段 | 值 |
|------|-----|
| 版本号 | 2.10.0-zh |
| 构建镜像 | worldmonitor `363174fe5f07` |
| 构建日期 | 2026-12-03 |
| 架构 | linux/amd64 |
| 基础镜像 | node:22-alpine (builder) + nginx:alpine (runtime) |
| RSS kill-switch | `RSS_DROP_UNREACHABLE=true` (C 方案, 375 不可达源不发请求) |
| RAG | bge-m3 (1024 维), 向量表 `wm.public.company_embeddings` 34 行 |
| 源库 | PostgreSQL 16, `wm` 库 `wm` schema 6 表, 78k 行新闻 |
| LLM | qwen3.8:27b (宿主 ollama), RAG embed: bge-m3 (宿主 ollama) |
