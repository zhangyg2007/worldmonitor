# worldmonitor 数据源可用性盘点

> 盘点日期：2026-12-02
> 判定口径：**以应用真实抓取链路为准**，不是容器裸连上游。
> - 主面板 feed 走 `worldmonitor` 服务端代理 `/api/rss-proxy?url=…`（见 `src/utils/proxy.ts:36`），
>   判定 = 该端点 HTTP 状态 + body 是否含真实 `<item>`/`<entry>`。
> - 中国商业三源走 `zh-collector` 直连上游 + 落 `wm.wm.zh_news_events`，判定 = 近 N 分钟 DB 入库增量 + 上游可达。
> - 容器内 `fetch`/`curl` 裸连国外域名普遍 `ETIMEDOUT`（出口受限），**不代表该源不可用**——代理路径是权威判据。

---

## 一、结论速览

| 层 | 可用 | 部分可用 | 不可用 |
|---|---|---|---|
| 中国商业三源（zh-collector） | 东财 / 财联社 / 微博 全实时 | — | — |
| 主面板直连 RSS（经应用代理） | HN / Verge / CNBC / TechCrunch / MIT Tech Review | BBC（部分区域可） | FT / Guardian（代理内超时） |
| 主面板 **GNews 代理**（`news.google.com/rss/search`） | — | — | **358/728 = 49% 全组 13s 超时** ← 最大风险点 |
| 金融/市场 API | 见下 | 网络可达、端点/鉴权门槛 | worldweatherapi（需 key） |
| 地图/瓦片 | CARTO | — | OSM 瓦片 + 高德（延后） |
| 本地基础设施 | 6/6 容器 healthy + PG + Redis + pgvector | — | — |

**一句话**：中国商业线全绿、科技/商业 RSS 多组经代理可拉取；**唯一系统性缺口是 Google News 代理**（占近半 feed，本机到 `news.google.com` 全超时），以及个别直连源（FT/Guardian）在代理内超时。

---

## 二、中国商业三源（zh-collector 实时采集，全部可用）

上游均为容器内真实可达，且落库持续有增量（权威判据 = DB 入库）：

| 源 | 上游端点 | 连通 | 入库速率(近时) | 最新抓取时间 | 状态 |
|---|---|---|---|---|---|
| 东方财富 | `np-listapi.eastmoney.com` | ✅ 200 | ~1.2 条/分 | 12-02 09:21:52 | ✅ 可用 |
| 财联社 | `www.cls.cn`（电报流接口） | ✅ 可达 | ~0.3 条/分 | 12-02 09:21:52 | ✅ 可用 |
| 微博 | `weibo.com/ajax/side/hotSearch` | ✅ 可见 | ~1.0 条/分 | 12-02 09:16:52 | ✅ 可用 |

- 源库：`wm.wm.zh_news_events` 已累积 78,481 条（weibo 45,965 / eastmoney 23,694 / cls 11,344）。
- 注意：`source_health` 表存在但**为空**（采集器未写健康快照，不影响数据流）。
- 78k 全量灌入向量库尚未做（bge-m3 单条 3–8s，成本高，按需单公司灌）。

## 三、主面板 feed（85/86 面板）

`src/config/feeds.ts` 共 **728** 个 feed 条目：
- **走 GNews 代理** `https://news.google.com/rss/search?…`：**358 条（49%）**
- **直连原生 RSS**：370 条

### 3.1 直连源（经应用代理 `/api/rss-proxy` 实测）

| 源 | 代理 HTTP | body | items | 状态 |
|---|---|---|---|---|
| Hacker News (hnrss.org) | 200 | ✅ | 有 | ✅ 可用 |
| The Verge | 200 | ✅ (Atom) | 有 | ✅ 可用 |
| CNBC | 200 | ✅ | 30 | ✅ 可用 |
| TechCrunch | 200 | ✅ | 有 | ✅ 可用 |
| MIT Tech Review | 200 | ✅ | 有 | ✅ 可用 |
| BBC World (feeds.bbci.co.uk) | 13s 超时 | — | 0 | ⚠️ 代理内超时（容器直连 ETIMEDOUT） |
| Financial Times (ft.com) | 13s 超时 | — | 0 | ⚠️ 代理内超时 |
| Guardian (theguardian.com) | 13s 超时 | — | 0 | ⚠️ 代理内超时 |

> 说明：代理上游超时阈值 ≈ 13s。直连源中「慢/重」的（BBC/FT/Guardian）在本机网络下超时；
> 轻量源（HN/Verge/CNBC/TechCrunch/MIT）经代理正常返回完整内容。

### 3.2 GNews 代理组（**系统性缺口**）

所有形如 `https://news.google.com/rss/search?q=site:…` 的 feed（覆盖 politics / us / europe / middleeast /
asia / africa / latam / ai / finance / gov / thinktanks / layoffs 等几乎所有地区与主题面板）在本机下
`/api/rss-proxy` 全部 `13s` 超时。容器裸连 `news.google.com` 亦 `ETIMEDOUT`（3 次重试全挂）。

**影响**：AP / Reuters / CNN / Kyiv Independent / 各大区域本地媒体（仅收录于 GNews、无原生 RSS 的）
这一大类，本机环境**拉不到**。这是当前最大的数据缺口，且是单域名依赖（`news.google.com`）。

## 四、金融 / 市场 / 其他 API

| 数据源 | 用途 | 状态 |
|---|---|---|
| `finance.yahoo.com` | 行情/市场 | ⚠️ 可达但反爬（403 裸连），应用带 UA/签名时可用 |
| `sec.gov` / `eia.gov` / `whitehouse.gov` | 政府/能源 | ⚠️ 网络可达（4xx 多为端点路径差异），需核对具体路径 |
| `attack.mitre.org` | 威胁情报 ATT&CK | ⚠️ 可达，端点待核 |
| `krebsonsecurity.com` / `gdeltproject.org` | 安全/地缘 | ✅ 可达 |
| `basemaps.cartocdn.com` | 地图瓦片 | ✅ 可用 |
| `tile/openstreetmap.org` | 地图瓦片 | ❌ 超时（高德瓦片延后作为替代方案） |
| `api.worldweatherapi.com` | 天气 | ❌ 需 API key，本机默认无 |

## 五、本地基础设施

| 组件 | 端口 | 状态 |
|---|---|---|
| worldmonitor | :3000 | ✅ healthy |
| worldmonitor-ais-relay | — | ✅ healthy |
| worldmonitor-redis | — | ✅ healthy |
| worldmonitor-redis-rest | :8079 | ✅ healthy（容器名带 hash 前缀） |
| zh-collector | :8081 | ✅ healthy |
| wm-pgvector | :5433 | ✅ healthy（34 行向量，report 4 + news 30） |
| 源库 postgres | :5432 | ✅ 3 库（postgres / yuxi / wm），wm 库 6–7 表 |

> 注意：**本地 `redis` 容器（yuxi/arq，仅 2 key）≠ worldmonitor 数据层**；worldmonitor 用自己编排的
> `worldmonitor-redis`（`REDIS_PASSWORD` 鉴权）。

---

## 六、不可用/受限清单（汇总）

1. **Google News 代理**（358 条 feed，49%）— 本机到 `news.google.com` 全超时。最大单点依赖缺口。
2. **BBC / FT / Guardian** 直连 RSS — 代理内 13s 超时（本机网络延迟），海外源「慢/重」者共性。
3. **OSM / 高德地图瓦片** — 超时 / 延后。
4. **weatherapi** — 无 key，默认不可用。

## 七、可用清单（汇总，本机可跑）

1. **中国商业三源** 全实时（东财 / 财联社 / 微博）。
2. **科技/商业 RSS**（经应用代理）：HN / Verge / CNBC / TechCrunch / MIT Tech Review。
3. **安全/地缘**：krebsonsecurity / gdeltproject。
4. **金融/政府**：yahoo / sec / eia / whitehouse（可达，按端点用）。
5. **地图**：CARTO 瓦片。
6. **本地栈**：6 容器 + PG + Redis + pgvector + 源库，全 healthy。

---

## 附：判定方法与复现

```bash
# 主面板 feed（应用权威链路，判定 = 该端点 HTTP + body items）
python3 - <<'PY'
import urllib.request, urllib.parse, re
def probe(u):
    u2 = "http://127.0.0.1:3000/api/rss-proxy?url=" + urllib.parse.quote(u, safe="")
    r = urllib.request.urlopen(urllib.request.Request(u2, headers={"User-Agent":"Mozilla/5.0"}), timeout=22)
    b = r.read()
    items = len(re.findall(rb"<item", b)) + len(re.findall(rb"<entry", b))
    return r.status, items
print(probe("https://hnrss.org/frontpage"))
print(probe("https://news.google.com/rss/search?q=site:reuters.com&hl=en-US&gl=US&ceid=US:en"))  # 预期 13s 超时
PY
```

```bash
# 中国源实时性（权威判据 = 近时入库增量）
docker exec postgres psql -U postgres -d wm -tAc \
 "select source, count(*) filter (where fetched_at > now()-interval '10 min') recent10m, max(fetched_at) from wm.wm.zh_news_events group by 1 order by 1 desc;"
```

---

## 八、GNews 缺口根因 + 缓解方案（12-02 续）

**根因（防"当成代码 bug 去修"）**：`api/rss-proxy.js` 的降级链是 `direct → fetchViaRailway`。
本地部署里 `WS_RELAY_URL = http://ais-relay:3004` 是**同机容器**（出口与 worldmonitor 同网），
**不是**公共部署的 Railway 海外出口。因此本机 `direct→relay` 救不回 GNews——已用 ais-relay 自带
curl 直打 `localhost:3004/rss?url=<GNews>` 验证，GNews/BBC/FT 全 **502**。三处独立探针同结论：

| 探针 | 结果 |
|---|---|
| worldmonitor 裸连 `news.google.com`（3 重试） | 全 `ETIMEDOUT`（DNS 解析成 NAT64 合成地址 `64:ff9b::`，真实 Google IP 不可达） |
| 应用权威链路 `/api/rss-proxy?url=<GNews>` | 13s/20s 超时 |
| relay 端点 `ais-relay:3004/rss?url=<GNews>` | 502 |

三处全断 ⇒ **本机网络出口硬限制，非代码 bug**（公共部署走 Railway 海外 relay 应正常）。

**缓解三选一**：
- **A（推荐，最小改动）**：给 `ais-relay` 换一个有海外出口的 relay（公共 `WS_RELAY_URL`+key），降级链不变。
- **B**：本地侧给 GNews/慢源挂透明代理（`https_proxy`）后重启容器。
- **C**：降级"直连源优先"，只拉本机可通的 370 条原生 RSS，舍弃 GNews 358 条（数据缺口换稳定性）。

> **执行（12-03，用户拍板 C）**：实施为更优的**构建期 kill-switch**（`RSS_DROP_UNREACHABLE` 构建 ARG，默认 OFF）而非运行时过滤——
> 不可达源**不发起任何网络请求**（比"直连源优先"更省），且公共部署不传该 ARG 则**零影响**，随时可回退。
>
> 改动 4 处：
> 1. `src/config/rss-unreachable.ts`（新增）：`isFeedUnreachable(url)` —— build 期折叠常量 `VITE_RSS_DROP_UNREACHABLE === 'true'`；白名单 hostname：`news.google.com`、`feeds.bbci.co.uk`、`www.bbc.com`、`ft.com`、`www.ft.com`、`theguardian.com`、`www.theguardian.com`
> 2. `src/services/rss.ts:288`：`fetchFeed()` 唯一 fetch 收口，URL 解析后 `if (isFeedUnreachable(url)) return []`，不再进网络
> 3. `Dockerfile`：`ARG RSS_DROP_UNREACHABLE=""` + `ENV VITE_RSS_DROP_UNREACHABLE="${RSS_DROP_UNREACHABLE}"`（vite build 前）
> 4. `docker-compose.yml` build args：`RSS_DROP_UNREACHABLE: "${RSS_DROP_UNREACHABLE:-}"`；`.env` 已设 `RSS_DROP_UNREACHABLE=true`
>
> 影响（本机打开后）：358 GNews + 11 BBC + 4 Guardian + 2 FT = **375 条 feed 全部跳过网络**；intel 面板的 Janes/USNI 等 GNews 源同被砍，intel 保直连可达源（Defense One/TWZ/Task&Purpose/Military Times/gCaptain/Oryx）；公共部署默认全源不变。回退：`.env` 置空 + `docker compose build worldmonitor` 重建。
>
> 与 A/B 的关系：A/B 解决后开关置空重建即恢复，代码无需改动。
