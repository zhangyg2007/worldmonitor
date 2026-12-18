# WorldMonitor 新闻 / RSS / Telegram / ACLED 完整配置指南

> 适用：`/data/projects/worldmonitor`（Docker Compose 栈）
> 验证日期：2026-09-23 · 所有路径与变量名均来自代码实测（`rg` 全仓确认）
> 前置：`docker compose up -d` 已跑，容器 worldmonitor(3000)、ais-relay(3004)、redis、redis-rest 在线

---

## 目录
1. [架构总览：新闻/RSS 的三条链路](#1-架构总览)
2. [第零步：先解决服务器出网（最关键）](#2-第零步出网)
3. [新闻 / RSS 配置（核心）](#3-news--rss)
4. [Telegram 配置（两套体系）](#4-telegram)
5. [ACLED / GDELT / FRED 离线导入](#5-离线导入)
6. [验收清单](#6-验收清单)
7. [速查表](#7-速查表)

---

## 1 架构总览

WorldMonitor 的新闻/RSS 数据流有三条：

```
┌─ 链路 A：前端面板 → 内置 feed（488 条）──────────────────────────────
│  1080p 桌面版"新闻摘要"面板（src/config/panels.ts: news-summary）
│  └─ fetch /api/_relay.js → ais-relay(3004) /rss?url=
│      └─ relay 服务端 fetch 目标 feed URL → 返回 XML
│      （relay 的 PROXY_URL 可指定住宅代理绕过风控，当前未设=直连）
│
├─ 链路 B：后端 seed/采集 → postgres news 表
│  scripts/_seed-utils.mjs: loadEnvFile 读 .env → 按 feed 列表拉取
│  数据落 postgres（yuxi 的 news 库）+ redis 缓存
│
└─ 链路 C：ACLED 冲突事件 → api/unrest/v1 + MCP conflict-events 工具
   server/_shared/acled-auth.ts: OAuth(acleddata.com/oauth/token)
   server/_shared/acled.ts:     read(acleddata.com/api/acled/read, Bearer, cache 24h)
   需要 ACLED_EMAIL / ACLED_PASSWORD（.env.local 已配，但 DNS 被墙→用离线工具）
```

**内置 feed 库位置**：`server/worldmonitor/news/v1/_feeds.ts`
- 共 **488 条**（476 直连 RSS 源 + 12 Google News 聚合）
- 覆盖：世界新闻、地缘政治、军事、制裁、网络安全、供应链、宏观经济等
- 每条结构：`{ name, url, tier?, type?, propagandaRisk? }`

**关键事实**：relay 已实现 RSS 代理转发（`/rss?url=`），意味着**服务器不需要浏览器 CORS**——只要 relay 容器能出站访问 feed URL 即可。当前服务器 DNS/出口被墙（GDELT、FRED、ACLED 均不可达），所以内置 488 条 feed 里**大部分 URL 在这台服务器上拉不到**。解决见第 2 节。

---

## 2 第零步出网

**这是所有新闻数据的总闸门**。测试：

```bash
# 在服务器上跑，逐条看哪个通
for h in data.gdeltproject.org feeds.bbci.co.uk www.theguardian.com \
         api.stlouisfed.org api.acleddata.com api.telegram.org \
         www.reuters.com feeds.bbci.co.uk; do
  printf "%-35s " $h; (timeout 4 curl -sI -o /dev/null -w "%{http_code}" https://$h && echo " OK") || echo " FAIL"
done
```

**如果大面积 FAIL（大概率是的）**，有三条路：

| 路线 | 做法 | 代价 |
|---|---|---|
| **A. 住宅代理（推荐）** | 订阅一个代理（Bright Data/GeoSurf/国内住宅池），把账号密码填到 relay 的 `PROXY_URL`（格式 `http://user:pass@host:port`），relay 的所有 RSS 出站走代理 | 代理费用，配置 1 分钟 |
| **B. 离线采集回传** | 用 `tools/offline-dataloader.html`（本目录）在你那台有网的机器采集，包上传服务器导入 | 需要定期回传，数据不实时 |
| **C. 换能出网的主机** | 把整套 docker 迁到一台境外/出网正常的机器 | 迁移成本最高 |

**推荐组合**：A（实时面板）+ B（GDELT/FRED/ACLED 大文件批量导入，代理不适合拉 GB 级数据）。

**relay 代理配置**（路线 A）：
```bash
# /data/projects/worldmonitor/.env 追加：
PROXY_URL=http://user:pass@proxy.example.com:8080
# 然后重建 relay 容器
docker compose up -d --build ais-relay
# 验证：
curl -s "http://localhost:3004/rss?url=https%3A%2F%2Ffeeds.bbci.co.uk%2Fnews%2Fworld%2Frss.xml" | head -c 300
```

> ⚠️ `PROXY_URL` 只影响 relay 的 RSS 出站和 Finnhub 兜底，不影响 ACLED（ACLED 走 worldmonitor 容器的 `server/_shared/acled.ts`，它没有代理口——所以 ACLED 必须离线导入或给 worldmonitor 容器单独出网）。

---

## 3 新闻 / RSS

### 3.1 内置 488 条 feed（零配置，只看出网）

feed 库已是现成的，**不要**重写。要"正常采集"= 让 relay/worldmonitor 能拉通。按 2 节解决出网即可。

验证面板数据：
```bash
curl -s "http://localhost:3000/api/_relay.js" | head -c 200     # relay 健康
curl -s "http://localhost:3004/rss?url=https%3A%2F%2Ffeeds.bbci.co.uk%2Fnews%2Fworld%2Frss.xml" | head -c 400
```

### 3.2 添加新 feed（推荐改服务端 feed 库）

feed 列表是服务端常量（`server/worldmonitor/news/v1/_feeds.ts`），加新源 = 在数组里加一条：

```ts
{ name: '某情报源',
  url: 'https://example.com/rss.xml',
  tier: 'core' /* 或 secondary/backbone */,
  type: 'news' /* 或 wire/gov/agency/blog */,
  propagandaRisk: 'moderate' /* low/medium/high */,
},
```
改完 `docker compose up -d --build worldmonitor`（服务端代码，必须重建）。

**前端自定义 feed**：如果只加给"某个用户看"，可用 `/api/mcp/` 的 feed 工具链，或走 2 节代理 + 面板搜索过滤。不建议改前端 `src/config/feeds.ts`（它只是引用服务端定义的视图层）。

**relay 的域名白名单**：relay 对 `url=` 参数没有硬性白名单（`rg` 确认），但 `PROXY_URL` 生效后任何域名都走代理。

### 3.3 Google News 聚合源（12 条）

`_feeds.ts` 里有形如 `https://news.google.com/rss/search?q=...` 的条目，由 relay 代理拉取。**这类源在国内主机几乎必败**，是 2 节要解决的典型。解决后无需额外配置。

### 3.4 前端"新闻摘要"面板参数

`src/config/panels.ts` 中 `news-summary` 面板的展示由 `panels.ts` + `src/components/news/` 控制，没有独立开关。面板是否出现在你的 1080p 桌面版取决于：
- `SITE_VARIANT` 配置（`src/config/variant.ts`）
- 桌面版布局是否把 `news-summary` 排进 grid

如果你希望"新闻摘要"成为默认首屏，需要调 `src/config/panels.ts` 的 panel 顺序——这是前端配置题，改完 `docker compose up -d --build` 即可。

---

## 4 Telegram

**⚠️ 先分清两套体系**（代码实测，别混）：

### 4.A OSINT 频道情报（读你订阅的频道 → 喂 Telegram Intel 面板）

这套是核心功能链，跑在 **ais-relay 容器** 里，用 **MTProto（GramJS，非 Bot API）**：

**三个必填变量**（注入 aisle-relay 容器）：

| 变量 | 怎么拿 | 说明 |
|---|---|---|
| `TELEGRAM_API_ID` | my.telegram.org/apps 申请 | 数字 |
| `TELEGRAM_API_HASH` | 同上 | 32 位 hex |
| `TELEGRAM_SESSION` | `scripts/telegram/session-auth.mjs` 交互式生成 | StringSession，含 `=`/`+`/`/`，**在 .env 里必须加单引号** |

**可选调优**（约 20 个，`TELEGRAM_` 前缀）：
- `TELEGRAM_CHANNEL_SET`（你的 `.env.local` 已设 `full`）— 频道集合档位，对应 `data/telegram-channels.json`
- `TELEGRAM_POLL_INTERVAL_MS` 等轮询/限流/缓存参数 — 默认值可用

**生成 SESSION**（在任意能访问 TG 的机器，如你那台离线机）：
```bash
cd /data/projects/worldmonitor/scripts
TELEGRAM_API_ID=<id> TELEGRAM_API_HASH=<hash> node telegram/session-auth.mjs
# 它会问手机号 + 2FA 码，最后打印：
# TELEGRAM_SESSION=...=
```
把打印的值（含等号）加单引号放进 `.env.local`。

**订阅哪些频道**：编辑 `data/telegram-channels.json`。当前内置是伊朗/中东冲突类（VahidOnline、AuroraIntel…）。做海外安全咨询建议按产品线加：
- 地缘/制裁：`@TheIntelCrab`、`@IntelSlava`、`@OSINTtechnical`
- 网络安全：`@TheDarknet`、`@BleepingComputer`
- 供应链/航运：`@TankerTrackers`、`@MaritimeExec`
这个我可以在你拍板产品线后再定制列表。

**影响的面板**：**Telegram Intel** 面板（`src/config/panels.ts` L125，`telegram-intel`，`premium: 'locked'`）——1080p 桌面版需解锁该面板。解锁走面板设置（`src/services/panel-settings.ts`）或 premium 流程（`src/services/premium.ts`）。

**前提条件**：ais-relay 容器必须能直连 `api.telegram.org`（149.154.x）。**你的服务器大概率出不去**（和 ACLED/GDELT 同理被墙）。先测：
```bash
docker exec ais-relay sh -c 'curl -fsSL --max-time 5 https://api.telegram.org 2>&1 | head -c 80'
```
如果 FAIL：要么给 relay 配上 2 节的代理（**注意：代理方案能否走 MTProto 取决于代理是否支持 TLS 隧道——不是所有代理都支持**），要么把 TG 拉取迁到离线机（走 `tools/offline-dataloader.html` 同套路，把 TG 消息导出后再导入）。

### 4.B 通知推送（告警 → 推 TG 聊天）

这套走 **Bot API**，两个变量：

| 变量 | 说明 | 你的现状 |
|---|---|---|
| `TELEGRAM_BOT_TOKEN` | @BotFather 申请，用于 `convex/http.ts` L556 `sendMessage` | **空** |
| `TELEGRAM_WEBHOOK_SECRET` | webhook `/api/telegram-pair-callback` 验签，**空则拒绝所有 webhook**（L499） | **空** |
| `VITE_TELEGRAM_BOT_USERNAME` | 前端"分享到 TG"按钮的 bot 显示名 | ✅ 已配（15 字符） |

**通知链**：事件告警 → `src/services/notifications-settings.ts`（per-用户订阅）→ 若 `channelType: 'telegram'` → Bot API。这条链**不需要** MTProto/session，只需要 `TELEGRAM_BOT_TOKEN` + 用户已配 `user_chat_id`。

**配置步骤**（如果你要通知链）：
1. @BotFather 建 bot → 拿 token → `TELEGRAM_BOT_TOKEN=<token>` 进 `.env.local`
2. 设一个 webhook secret（随便一串，只要非空）→ `TELEGRAM_WEBHOOK_SECRET=<secret>`
3. 目标用户先在 bot 里发一次 `/start`（建立 user_chat_id）
4. 在面板"通知设置"里把某事件源勾上 telegram 渠道

**Demo 阶段**：如果只要 OSINT 面板（读频道），**4.B 可以全不配**——那是"推给我"的附加功能，不是面板数据源。

### 4.C 把 TELEGRAM 变量挂进 relay 容器

`.env.local` 里的变量要**被 compose 读到**。当前 `docker inspect` 确认两个容器 **Config.Env 里一个 TELEGRAM 都没有**——说明没挂。两种挂法：

```bash
# 法 1（推荐，不改 compose）：docker-compose 项目根目录放 .env，变量名与代码里 process.env.X 对齐
echo 'TELEGRAM_API_ID=...' >> /data/projects/worldmonitor/.env
echo 'TELEGRAM_API_HASH=...' >> /data/projects/worldmonitor/.env
echo 'TELEGRAM_SESSION='''...'''' >> /data/projects/worldmonitor/.env   # 注意单引号
docker compose up -d --build ais-relay

# 法 2：改 docker-compose.yml/override.yml，给 ais-relay 的 environment 段显式加
# environment:
#   - TELEGRAM_API_ID=${TELEGRAM_API_ID}
#   - TELEGRAM_API_HASH=${TELEGRAM_API_HASH}
#   - TELEGRAM_SESSION=${TELEGRAM_SESSION}
#   - TELEGRAM_CHANNEL_SET=${TELEGRAM_CHANNEL_SET:-full}
# 然后 docker compose up -d --build ais-relay
```

**验证**：
```bash
docker exec ais-relay env | grep -i telegram      # 应看到 4 个变量
tail -f .docker-compose/ais-relay.log | grep -i telegram   # 看登录/拉取日志
curl -s http://localhost:3000/api/telegram-feed | head -c 300   # 前端数据接口
```

---

## 5 离线导入

### 5.1 ACLED（DNS 被墙，必须离线）

工具已就绪：`tools/offline-dataloader.html`。

1. 在你那台有网机器上打开 `offline-dataloader.html`
2. 填 ACLED 账号 + 日期区间（免费档限额低，别拉太大）
3. 点「登录并采样」→ 成功后点「导出 acled_events.json」
4. 上传到服务器 `/data/projects/worldmonitor/imports/acled_events.json`
5. 运行导入脚本（见 5.4）

### 5.2 GDELT

同样走工具：填日期区间 → 「拉取 lastupdate 清单」→ 浏览器直接下载 zip（CORS 开放）或「复制 curl 批量命令」在联网机跑 → 上传 zip 包 → 导入。

### 5.3 FRED

工具填 Key + 序列 ID（默认 CPIAUCSL 等 7 个）→「生成下载清单」→「复制 curl」在联网机跑 → 上传 `fred_*.json` → 导入。

### 5.4 导入脚本（待实现 — 本指南先占位）

`tools/import-offline-pack.mjs` 负责把上面三类的包写入 postgres/redis。这是 Phase B 落地项（25~35 人天计划里的 W1），**当前尚未写**。导入逻辑：
- ACLED → `server/_shared/acled.ts` 的 cache 结构（或直接入 postgres unrest 表）
- GDELT zip → 解压 → 入 postgres events 表
- FRED → 入 postgres macro/metrics 表

> ⚠️ **当前你手里能用的**是工具端（采集）和文档，**导入端脚本**是下一步开发项。如果你急着让面板有数据，可以先把 ACLED 的 JSON 直接贴给 LLM 走 MCP（无需入表），或走 `api/telegram-feed.js` 的路子把 JSON 读进内存展示。

---

## 6 验收清单

按顺序跑，每条都有预期输出：

```bash
cd /data/projects/worldmonitor

# 0) 容器健康
docker ps | grep -E 'worldmonitor|ais-relay|redis'

# 1) relay RSS 代理能拉到 feed（依赖 2 节出网）
curl -s "http://localhost:3004/rss?url=https%3A%2F%2Ffeeds.bbci.co.uk%2Fnews%2Fworld%2Frss.xml" | head -c 200
# 预期：XML <?xml ...><rss ... 或 <channel>

# 2) 新闻 API 端点（真实路由，见 src/generated/.../news/v1/service_server.ts）
curl -s "http://localhost:3000/api/news/v1/list-feed-digest" | head -c 300

# 3) 冲突事件链路（走离线导入前会 500/超时）
curl -s "http://localhost:3000/api/unrest/v1/list-unrest-events" | head -c 200

# 4) Telegram 变量已挂载
docker exec ais-relay env | grep -i ^TELEGRAM_

# 5) Telegram feed 数据
curl -s "http://localhost:3000/api/telegram-feed" | head -c 300

# 6) 面板渲染（浏览器）
# 开 http://localhost:3000 ，确认新闻摘要 / Telegram Intel 面板有数据
```

**通过标准**：
- 1–3 返回真实数据（非空/非 500）
- 4 至少有 API_ID/HASH/SESSION 三个
- 5 返回非空 JSON
- 6 面板能看到条目

---

## 7 速查表

### 环境变量清单（按作用域）

| 变量 | 注入容器 | 状态 | 作用 |
|---|---|---|---|
| `TELEGRAM_API_ID` | ais-relay | ❌ 空 | MTProto 应用 ID |
| `TELEGRAM_API_HASH` | ais-relay | ❌ 空 | MTProto 应用 HASH |
| `TELEGRAM_SESSION` | ais-relay | ❌ 空 | MTProto StringSession（单引号包裹） |
| `TELEGRAM_CHANNEL_SET` | ais-relay | ✅ `full` | 频道集合档位 |
| `TELEGRAM_BOT_TOKEN` | worldmonitor | ❌ 空 | 通知推送 Bot |
| `TELEGRAM_WEBHOOK_SECRET` | worldmonitor | ❌ 空 | webhook 验签 |
| `VITE_TELEGRAM_BOT_USERNAME` | 前端 | ✅ | 分享按钮显示名 |
| `PROXY_URL` | ais-relay | ❌ 空 | RSS 出站代理（路线 A） |
| `ACLED_EMAIL` / `ACLED_PASSWORD` | worldmonitor | ✅ 已配（DNS 被墙） | 冲突事件（走离线导入） |
| `FRED_API_KEY` | worldmonitor | ✅ 已配 | 宏观指标 |
| `UCDP_ACCESS_TOKEN` | worldmonitor | ✅ 已配（200 通） | 冲突事件 |
| `OLLAMA_BASE_URL` | worldmonitor | ✅ `http://172.17.0.1:11434` | 本地 LLM |

### 文件清单（本目录 `tools/`）

| 文件 | 用途 |
|---|---|
| `offline-dataloader.html` | 离线采集工具（打开即用，浏览器本地跑） |
| `NEWS-RSS-TELEGRAM-CONFIG.md` | 本文件 |
| `MOCK-DATA-DESIGN.md` | Mock 数据设计文档（架构 + schema，不写代码） |
| `README.md` | 本目录索引 |

### 常见故障

| 症状 | 原因 | 处置 |
|---|---|---|
| 面板空白、relay 日志 `fetch failed` | 服务器出网被墙 | 2 节 A/B 路线 |
| ACLED 500 / 超时 | DNS 不可达 | 5.1 离线导入 |
| FRED 429 | 免费档限额 1/5s | 工具已加 sleep；或降频 |
| GDELT 429 | 同上 | 工具已 5s/请求 |
| Telegram 登录卡住 | `api.telegram.org` 不可达 | 4.A 末尾说明：离线机生成 SESSION 后上传，但拉取仍要 relay 能出站 |
| `.env` 改了不生效 | compose 未重建 / 变量没挂到对应容器 | `docker compose up -d --build <service>` + `docker exec <c> env | grep` |
| SESSION 值被截断 | `loadEnvFile` 会吃 `#` 后内容 | 单引号包裹（`loadEnvFile` L336 剥引号保留特殊字符） |
