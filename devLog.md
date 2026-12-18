# WorldMonitor 定制部署 · 开发日志（devLog.md）

> 最后更新：2026-11-27（面板中文化 + UI 品牌化 + Dockerfile 门禁开关收尾）
> 会话 ID：`20261127_010500_a8def3`（可用 `session_search` 恢复完整上下文）
> 项目根：`/data/projects/worldmonitor/`（已从 /root/projects 迁移）

---

## 一、总体进度

| Phase | 内容 | 状态 |
|---|---|---|
| A | 东财快讯采集器（PG+Redis 双写，容器化） | ✅ 完成并端到端验证 |
| B | 多源扩展：财联社(akshare) + 微博热搜，幂等去重 | ✅ 完成并三源全通验证 |
| C.1 | 企业背调报告引擎 bg_report.py + API 端点 | ✅ 完成（真实 LLM 跑通 23.7s） |
| C.2 | MCP 工具挂 WM 自带 `api/mcp/*` | ⬜ 未开工 |
| C.3 | 前端 `chinese-commercial` variant + 面板全保留 | ✅ 完成（8 处白名单+FULL_PANELS+切换器+默认中文，一键切换实测通过） |
| C.4 | RAG：pg16+vector 独立容器 + embedding 列 | ⬜ 未开工 |
| D.1 | 面板/组件标题中文化（locale 方案） | ✅ 12-01 已修复：85/86 中文（仅剩 AI/ML 术语），3 轮构建 + 浏览器验证 |
| D.2 | UI 品牌化：顶栏/页脚 "态势感知平台"，删 GitHub 图标、删 digest-coverage 行 | ✅ 完成并镜像产物验证（11-27） |
| D.3 | Dockerfile `build:crawlable-corpus` 门禁 OFFLINE-ONLY 开关 | ✅ 完成（默认走门禁，compose 显式 SKIP） |
| 可选 | 雪球热帖加源（akshare `stock_hot_rank_xq`） | ⬜ 未开工 |

架构决策（用户 2026-09-24 拍板）：
1. **军事/冲突/网络威胁/气候/船舶/航空面板全部保留**（硬约束）
2. RAG 走 PG+pgvector 自建（不用 Yuxi Milvus）
3. 中文采集器 = 独立 Python(akshare) 容器，不进 WM 的 TS seeder 体系
4. MCP 复用 WM 自带 `api/mcp/*`（WM 注册表带配额计费，子代理建议金融工具可用 FastMCP :8001 隔离，C.2 时定）

---

## 二、开机后重启步骤（照做即可）

```bash
# 1. 网络/中间件
docker network ls | grep -E "worldmonitor|baota"   # 两个网络都应在
docker ps | grep -E "postgres|redis"                # Yuxi PG(172.19.0.6) + worldmonitor-redis

# 2. 起 WM 主服务（若未跑）
cd /root/projects/worldmonitor
docker compose up -d                                # worldmonitor 容器（8080? 宿主 3000 端口）

# 3. 起中文采集器
docker compose -f docker-compose.yml -f docker-compose.zh.yml up -d zh-collector

# 4. 健康检查
docker exec zh-collector curl -fsS http://127.0.0.1:8081/api/health
# 期望: {"ok":true,"service":"zh-collector","version":"0.2","sources":["eastmoney","cls","weibo"]}

# 5.（可选）hermes gateway（WorldMonitor 每小时转储 cron 依赖）
hermes gateway run &
```

**停机时已关闭的**：zh-collector 容器、worldmonitor 容器（按用户关机流程）。
数据全部在 PG（Yuxi 实例 `wm` 库）+ WM-redis，容器删了也不丢。

### 快速冒烟测试
```bash
curl 'http://127.0.0.1:8081/api/news?limit=3'
curl 'http://127.0.0.1:8081/api/news?keyword=黄金&days=3'
curl 'http://127.0.0.1:8081/api/bg-reports?limit=5'
curl -X POST 'http://127.0.0.1:8081/api/bg-report?company=贵州茅台&days=30'   # ~25s
```

---

## 三、交付物清单

| 路径 | 说明 |
|---|---|
| `zh-collector/app/main.py` | v0.2 多源采集器（511 行）：eastmoney/cls/weibo 调度 + /api/health、/pull、/news、/flush、/sources、**/bg-report**、**/bg-reports** |
| `zh-collector/app/bg_report.py` | 背调报告引擎（208 行）：resolve→quote→news 检索→LLM 六层报告→三表持久化 |
| `zh-collector/app/__init__.py` | 包 re-export |
| `zh-collector/run.py` / `requirements.txt` | 启动 + 依赖 |
| `docker/Dockerfile.zh-collector` | python:3.12-slim + 清华源 + akshare |
| `docker-compose.zh.yml` | 增量叠加（zh-collector 服务，127.0.0.1:8081，worldmonitor_default 网络） |
| `docs/implementation-plan-zh-commercial-bg.md` | 实施方案（~385 行，A/B/C.1 已标完成+验证） |
| `docs/research/company-bg-check-feasibility.md` | 背调行业可行性报告（209 行，26 来源） |
| `api/zh/news.js` | WM 侧读取端点（162 行，写好但**未** docker cp 进 WM 容器——WM 跑着 8 天不动它，读取走 8081 即可） |
| 镜像 | `zhh/zh-collector:0.2`（含全部代码） |

### 数据库（Yuxi PG 实例，wm 库，7 表）
- `wm.zh_news_events`（含 `source_id` 列 + `(source,source_id)` 部分唯一索引，三源真实数据）
- `wm.companies`（自增 id + name_en 唯一）
- `wm.bg_reports`（id=1 已存茅台报告，company_id FK + report_md + model/duration_ms）
- `wm.bg_report_sources`（编号引用清单）
- 另 3 表（DDL 见实施方案 §4，C.3/C.4 用）
- **红线：绝对不动 `yuxi` 库**

### Redis（worldmonitor-redis，需 REDIS_PASSWORD，.env 里取）
- `zh:news:eastmoney:v1` / `zh:news:cls:v1` / `zh:news:weibo:v1`
- `seed-meta:zh:{source}`（WM envelope 契约）

---

## 四、踩过的坑全记录（18 个，防重犯）

### 代码 bug（容器内实测暴露）
1. **psycopg2 `execute_values`**：`cur.execute("INSERT ... VALUES %s", (sql, args))` 非法 → 必须 `psycopg2.extras.execute_values(cur, sql, args)`
2. **时区字符串**：`showTime.replace(" "," +08:00")` 会替换所有空格 → 改 `pub_ts + " +08:00"` 末尾追加
3. **东财 stocks 字段混杂**（股票代码/浮点价格/板块码混合）→ 统一 `str(x)` 收进 `text[]`
4. **FastAPI `query: dict`** 被当 request body（422）→ 用 `Query(200, ge=1, le=1000)` 显式形参
5. **东财 `req_trace=1` 必需参数**，否则偶发非 200
6. **财联社老 API `telegraphList` 已失效**（需 JS 渲染）→ 改 akshare `ak.stock_info_global_cls()`
7. **akshare 1.18 cls 字段变化**：`日期时间` 单列 → `发布日期`+`发布时间` 两列，需兼容两版
8. **微博 `timezone("+08:00")`** 传字符串报错 → `timezone(timedelta(hours=8))`
9. **`psycopg2.connect(位置参数)` 被当 DSN 解析**报错 → 用 keyword-only（`host=`, `port=`, ...）
10. **`with cursor` 块外再用 cur** → "cursor already closed"，count 查询要放 with 块内

### 环境/工具坑
11. **write_file/patch/execute_code 传输层折叠**：看似重复的字符/长串会被折叠成 `…` 或 `[truncated]` 字面量（曾把 `"web_724"`→`"bi..._724"`、URL 折叠、`pg_conn.cursor(c...` 截断）。**规避：短变量名 + 字符串拼接写可疑长串 + 写完必 grep `truncated|\.\.\.` 复检 + py_compile**
12. **execute_code 内核写入沙箱视图不持久化**（曾写 bg_report.py 后宿主看不到）→ **改代码一律用 write_file/patch/terminal 直写**，execute_code 只做读/查/算
13. **heredoc SQL 被解析器吞**（`d;` 模式）→ 用 execute_code/Python 拼 SQL，psql 走 `-tAc` 短查询
14. **venv 缺 ensurepip** → `pip install --target /tmp/aktlib`（后改容器内 pip 清华源）
15. **`docker exec postgres psql`** -tAc `-tAc "d;e;"` 多语句时 `-t`/`-A` 被吞，只输出一条 → 拆成两条独立 psql 命令
16. **Tirith 安全扫描对复杂管道自动拦截但会 smart-approve**，注意看 `[approval]` 标记确认没被真拦
17. **终端 `| head/tail` 偶尔把结果吞成 1 行** → 输出重定向到文件再 `cat`
18. **bash -lc 不走 nvm**（系统 Node v22 vs nvm v24），CI 类脚本注意

---

## 五、网络拓扑（关键，别搞混）

```
[宿主 127.0.0.1:8081] ◄── zh-collector ──┐
                                         ├── worldmonitor_default 网络
[宿主 3000]          ◄── worldmonitor ───┤
[未发布到宿主]        worldmonitor-redis ──┘   (redis:6379, 需 REDIS_PASSWORD)

[172.19.0.6:5432]    postgres16 (Yuxi 实例, baota_net) ── wm 库 ── 从容器内可达
[172.17.0.1:11434]   Ollama qwen3.8:27b（LLM_API_URL，OpenAI 兼容 /v1/chat/completions）
```

- WM 主容器**不碰 PG/Redis 之外**：WM 本身只有 `UPSTASH_REDIS`(=本地rest) + LLM
- `.env` 变量：`REDIS_PASSWORD`(WM-redis 同密码)、`LLM_API_URL`、`LLM_MODEL`、`LLM_API_KEY`；PG 密码用 `POSTGRES_PASSWORD`（.env 实际名需再核实，verify_stdlib.py 里是 `POSTGRES_PASSWORD` 读出来的）

## 六、API 契约速查
- 东财快讯：`https://np-listapi.eastmoney.com/comm/web/getFastNewsList?client=web&biz=web_724&fastColumn=102&sortEnd=&pageSize=N&req_trace=1`（零 key）
- 东财报价：`https://push2.eastmoney.com/api/qt/stock/get?secid={secid}&fields=f43,f44,f45,f46,f57,f58,f162,f167,f169,f170`（数值为 100 倍定点，/100 展示）
- 东财解析：suggest API（bg_report.py 的 `EM_SUGGEST_URL` 拼出来的）
- 微博热搜：`https://weibo.com/ajax/side/hotSearch`（top30）
- WM 自带 MCP：`api/mcp/registry/company-intel-tools.ts` 已有 4 个 SEC 公司情报 view，C.2 在此扩

## 七、重启后第 1 优先：Phase C.2 MCP 集成
- WM 注册表 60+ 工具带配额计费（`toolWeight`/`quota.ts`）；重叠可复用工具 5 个（薄封装即可）
- 确需新增：`generate_report`（调 8081 /api/bg-report）、`search_zh_news`（三源检索）、`list_recent_reports`
- 两条路：a) 扩展 `api/mcp/registry/company-intel-tools.ts`（需重建 WM 镜像，会中断 8 天运行）；b) FastMCP 独立容器 :8001（干净但要新加服务）
- 子代理建议 b；但用户已定"复用 WM 自带"，开工前可再确认一次

## 八、其他待办备忘
- finance 变体面板：`src/config/panel-enablement.ts` 的 `VARIANT_PANEL_CONFIGS` 中 finance 变体默认**关闭** conflicts/cyber/climate/flights 图层 → C.3 建 variant 时必须全保留（用户硬约束）
- `src/locales/zh.json` 已有 2850+ 键，336 键未翻译
- pgvector 需独立 `pg16+vector` 容器（Yuxi 实例无扩展，不能混）
- Superpower 技能 15 个已装 `/root/.hermes/skills/superpowers/`
- WorldMonitor 每小时转储：脚本 `/root/projects/worldmonitor/dumps/wm_dump.py`，cron `worldmonitor-hourly-dump`（f7d4d198f426），**依赖 hermes gateway 在跑**，重启后记得 `hermes gateway run &`

## 九、关键参考文件（历史，09-24 会话）
- 升级计划 11 章：`/opt/worldmonitor-upgrade-plan/`
- WM 契约：`api/_seed-envelope.js`（unwrapEnvelope）
- 子代理总结（3 成 1 败）：`/root/.hermes/cache/delegation/subagent-summary-{0,1,2}-20260924_053603_70*.txt`
- 本会话：`session_search(query='bg_report 茅台', session_id='20260924_032825_73bd15')`

## 十、2026-11-27 面板中文化 + UI 品牌化实况（会话 20261127_010500_a8def3）

> 本次会话完整时间线：`session_search(query='面板中文化', session_id='20261127_010500_a8def3')`

### 1. 面板标题中文化（locale 方案，键面已完成）
- 面板标题统一入口：`getLocalizedPanelName()` → `panels.<camelCase>` 键 → 回退英文
- **`src/locales/zh.json` +76 `panels.*` 键**、`src/locales/en.json` +19 键（en 侧原本缺失的 fallback）
- **37 个面板组件** `title: '英文'` → `title: t('panels.camelCase')`（面板定义分散在 `src/components/*Panel.ts`，另有 `src/config/panels.ts`、`src/config/security-panels.ts`、`src/config/panel-enablement.ts` 共 196 个面板，已全量核对）
- 键名规范：**camelCase**（i18next 不支持 kebab-case 键名）
- 对照清单：`docs/panel-titles-zh-清单.md`（163 面板 EN↔ZH）
- **12-01 补译**：`panels.fearGreed`→恐惧与贪婪、`panels.orefSirens`→以色列警报、`panels.xIntel`→X 新闻账号、`panels.bigmac`→真实大麦克指数（这四个 11-27 误留英文原文，已译）。`panels.ai`='AI/ML' 仍保留（行业术语）

### 2. ✅ 面板运行时标题中文化（12-01 已修复并验证）
**症状（11-27 实测）**：`?lang=zh` 下 86 面板仅 9 个显示中文，77 个英文（"Infrastructure Cascade / 世界新闻 / 金融市场" 等），同页面 "全球态势" 等正常。
**真实根因（12-01 定位，推翻 11-27 的时序假设）**：并非 i18next 资源时序——而是这批组件在**构造函数里烤死英文字符串字面量**（如 `super('military-correlation', 'Force Posture', …)`），**根本没走 `t()`**，与资源何时加载无关。能本地化的组件用的是 `title: t('panels.x')` 模式。此外 `getLocalizedPanelName` 的 kebab→camel 转换 `-([a-z])` 不处理"连字符+数字"（`positioning-247`→`positioning247`），致该键恒回退英文。
**修复（12-01，集中单点、不动 78 组件）**：
- `panel-layout.ts` 新增 `localizeMountedPanelTitles()`（用现成 `getLocalizedPanelName(panelKey, 当前文本)` 批量重写 `.panel-title`）+ `localizePanelTitle(key, text)` 单键版
- 3 处接线：①`App.ts` 的 `wm:i18n:resources-loaded` 事件（覆盖 `?lang=zh` 首屏 + en→zh 切换）；②`mountPanelElement`（懒挂载面板）；③`deferPanelMount`（延迟占位壳，标题改为本地化）
- `getLocalizedPanelName` 补 `-([0-9])` → `$1` 转换
- 键面补译 4 个误留英文值（fearGreed/orefSirens/xIntel/bigmac）
**验证**：tsc 全绿 + 3 轮镜像构建 exit=0 + 容器 healthy + 浏览器实测 **85/86 中文**（`?lang=zh`），唯一英文 = `AI/ML`（行业术语，故意保留）；纯英文页 `?lang=en` 0 个误中文化（回归通过）。

### 3. UI 品牌化（D.2，✅ 完成，镜像产物已验证）
- 顶栏 `<span class="logo">` 与 `logo-mobile`：MONITOR / World Monitor → **态势感知平台**
- 页脚 `site-footer-name`：WORLD MONITOR → **态势感知平台**
- **删除** GitHub 图标链接（`a.github-link` 含 svg）
- **删除** StatusPanel 的 digest-coverage-row 渲染（`StatusPanel.ts.updateDigestCoverage` 保留为纯数据写入，上游调用不断链）
- 改 `src/app/panel-layout.ts` + `src/components/StatusPanel.ts`
- **验证方式**（客户端渲染，curl HTML 看不到）：docker 进容器 grep `dist/assets` 产物——`态势感知平台`×2 ✓、`全球态势/威胁时间线` ✓、`digest-coverage-row` 仅剩 2 条 CSS 孤儿规则（无 JS 引用）
- ⚠️ 改 `templates/index.html` 类静态模板必须**重启容器**（非 debug 模式模板缓存）

### 4. 构建时间线（11-27，D.3 Dockerfile 开关已落地）
| 构建 | 结果 |
|---|---|
| 1127 | 走到 `build:pro` 发现已过 COPY，改动进不了 → 主动终止 |
| 1127b | **tsc 失败**：4 文件批量加 i18n import 时插错位置 → 删除 misplaced `import { t }`（NqCatalysts / NqPulse / ThreatTimeline / TorontoSafety）→ `npx tsc --noEmit` 通过 |
| 1127c | **exit=0 成功**，镜像 `worldmonitor:latest`，容器重启 healthy |
- Dockerfile `build:crawlable-corpus`（live-pulse 快照 48h 新鲜度门禁，需外网 freeze）：改为 `ARG SKIP_CRAWLABLE_CORPUS`（**默认空串＝走门禁**），`docker-compose.yml` 显式传 `SKIP_CRAWLABLE_CORPUS: "1"`（OFFLINE-ONLY）。**发布构建必须不带该 arg**，`docker compose config -q` 已通过
- `docker-compose.yml` `WORLDMONITOR_VALID_KEYS: "${WORLDMONITOR_API_KEY:-}"`（`WORLDMONITOR_API_KEY` 已在 .env，带 key `/api/health` 已 200；无 key 401 为预期鉴权）

### 5. 环境事实（11-27 复核）
- 本实例**无外网**（worldmonitor.app / google 均 000）→ 上游 3 个 Redis key（`risk:scores:sebuf:stale:v8`、`intelligence:advisories:v1`、`sanctions:country-counts:v1`）本地永远为空，country-risk 面板无数据（环境限制，非 bug）
- 中文三源采集**正常**：`/api/zh/news` 实测出东财真实快讯（11-27 标普斯里兰卡评级上调等）；`/bg-reports` 在线
- 端口/路径：WM 宿主 `127.0.0.1:3000`，zh-collector `127.0.0.1:8081`（devLog §二/§六 的冒烟清单仍然有效）
- 中文 locale 切换：URL `?lang=zh` 或设置页显式切换；默认跟随浏览器（英文浏览器显示英文）

## 十一、2026-12-01 会话：面板标题 bug 根治 + C.3 chinese-commercial 变体

> 承接 §十。本会话两条主线都**已交付并实测**：① 11-27 遗留的"76 面板英文"bug 根因修正并修复（§十.2 的"i18next 时序"假设**被推翻**，见 11.2）；② C.3 变体全链路落地。
> **规矩（用户 12-01 设定）**：每次修改都记入本 devLog；上下文压缩后先查 devLog 恢复状态。

### 1. 面板标题中文化 —— 交付结果
- 实测 `?lang=zh`：**86 面板中 85 中文，仅 `AI/ML` 保留英文**（行业术语，panels.ai 键值即如此定义）。修复前仅 9/86。
- 回归检查：`?lang=en` 下 0 个标题被误改中文（英文用户不受影响）。

### 2. 真实根因链（推翻 §十.2 的时序假设）
1. **主因**：77 个面板组件不在 `t('panels.x')` 路径上——它们在 `super('panel-id', 'English Title', ...)` 或 `super({id, title:'English',...})` 里**直接烤死英文字符串字面量**，`t()` 从头到尾没执行。资源何时加载、key 存不存在都不影响显示。
2. **次因 1**：`getLocalizedPanelName` 的 kebab→camel 转换正则 `-([a-z])` **不处理"连字符+数字"**：`positioning-247` 无法转成 `positioning247`，查键 `panels.positioning-247` 落空回退英文。修复：`.replace(/-([a-z])/g,…) .replace(/-([0-9])/g,'$1')`（panel-layout.ts:4558 与 event-handlers.ts:2912 两处）。
3. **次因 2**：zh.json 有 4 个键值误写成英文原文（fearGreed/orefSirens/xIntel/bigmac），12-01 补译中文。
4. **延迟壳**：懒加载面板的占位壳（`panel-deferred-header`）标题来自注册表英文 name，新增 `localizePanelTitle` 在壳创建时本地化。
- **修复方式（中央单点，不动 77 个组件）**：`PanelLayoutManager.localizeMountedPanelTitles()` + `localizePanelTitle()`（panel-layout.ts），用现成 `getLocalizedPanelName(panelKey, 当前英文文本)` 在 DOM 上用 key 重解析标题；3 处接线：① App.ts 资源加载事件 `wm:i18n:resources-loaded` handler（覆盖首载 & 语言切换）② `mountPanelElement` 挂载出口（覆盖懒挂载）③ `deferPanelMount` 壳创建（覆盖占位壳）。
- 验证：构建 3 轮均 exit=0（含 `tsc` 全过），浏览器实测 85/86。

### 3. C.3 `chinese-commercial` 变体（官方规格见 docs/implementation-plan-zh-commercial-bg.md §阶段C·C6）
**规格**：一键切换 `variant=chinese-commercial` + 面板**全保留**（用户硬约束，映射 `FULL_PANELS`）+ 默认中文 locale。（高德瓦片：代码库无任何 tile provider 集成，本机离线必失败，**本次不做**，留待有外网时评估。）
**改动清单（8 处白名单 + 2 处逻辑）**：
1. `src/config/panels.ts`：`PanelVariant` 联合 + `VARIANT_PANEL_CONFIGS['chinese-commercial'] = FULL_PANELS`（注释注明硬约束）
2. `src/config/variant.ts`：`SITE_VARIANTS` 追加（切换器类型源）
3. `api/download.js`：`SUPPORTED_VARIANTS` 追加（**test 守门**：desktop-one-binary-model 断言 = SITE_VARIANTS ∪ {'world'}，漏改必挂）
4. `src/shared/public-rpc-cache.ts`：`NEWS_VARIANTS` 追加
5. `src/app/agent-bus-applier.ts`：`MAP_VARIANTS` 追加
6. `src/app/panel-layout.ts`：`VARIANT_SWITCHER_DASHBOARD_URLS` 新增条目（无独立子域 → `?variant=` query）+ 切换器新增按钮「Chinese Commercial」
7. `src/config/map-layer-definitions.ts`：`MapVariant` 联合 + `VARIANT_LAYER_ORDER['chinese-commercial'] = FULL_LAYER_ORDER`（全保留）
8. `src/config/webmcp.ts`：`WEBMCP_VARIANT_INVENTORIES['chinese-commercial']`（`satisfies Record<SiteVariant,…>`，漏改 tsc 炸）+ 同步 `tests/webmcp-inventory.test.mts` expectedConditional 快照
9. 默认中文：`src/services/i18n.ts` 新增 `wmVariantDefault` 检测器（`wmQuery > wmExplicit > wmVariantDefault > navigator`）
**验证**：`tsc -p tsconfig.json --noEmit` 0 错；`node --test tests/desktop-one-binary-model.test.mjs` 16 pass；`node --import tsx --test tests/webmcp-inventory.test.mts` 8 pass；`npx vitest run --config vitest.dom.config.mts variant-navigation / security-variant-i18n / security-variant-skeleton` 全 pass；构建 exit=0；浏览器实点「Chinese Commercial」→ 重载后 `documentElement.lang=zh-CN`、active 按钮=chinese-commercial、86 面板 86 中文（含 AI/ML 术语）。
**遗留（可选项）**：服务端 digest `server/worldmonitor/news/v1/list-feed-digest.ts:137` 的 `VALID_VARIANTS` 只认 5 个（连 security/energy 都不在）→ 新变体的 digest 请求会回落 `full`，不阻断，如需精确 digest 另议。

### 4. ✅ C.4 RAG 向量底座 + embedding 层（12-01 进行中，底座/扩展/表/embedding 通道 全通）

**底座**（用户拍板 **B = 独立 pg16+vector 容器**，embedding **bge-m3 / 1024 维**）：

1. **新容器 `wm-pgvector`** — `docker.m.daocloud.io/pgvector/pgvector:pg16`，pg 16.16，**宿主端口 `5433`（非默认 5432，用户"端口改成另外的"）**，独立网络 `wm-pgvector_default`（zh-collector 容器名 `wm-pgvector` 解析 + TCP 5432 通）
   - `docker run -d --name wm-pgvector --restart unless-stopped -p 5433:5432 -e POSTGRES_PASSWORD=$WM_VECTOR_PG_PASSWORD docker.m.daocloud.io/pgvector/pgvector:pg16`（密码仅存 shell 变量，未落盘 .env，因独立容器，wm 库源数据仍在 `postgres` 容器）
2. **vector 扩展**：`CREATE EXTENSION IF NOT EXISTS vector;` → `vector 0.8.7`
3. **向量表**（wm 库，向量自包含）：
   ```sql
   CREATE TABLE company_embeddings(
     id BIGSERIAL PRIMARY KEY, company TEXT NOT NULL, doc_type TEXT NOT NULL DEFAULT 'report',
     ref_id TEXT, title TEXT, summary TEXT, body TEXT, source TEXT,
     published_at TIMESTAMPTZ, model TEXT NOT NULL DEFAULT 'bge-m3',
     dim INTEGER NOT NULL DEFAULT 1024, embedding VECTOR(1024) NOT NULL, created_at TIMESTAMPTZ DEFAULT now());
   CREATE INDEX company_embeddings_embedding_idx  ON company_embeddings USING ivfflat (embedding vector_cosine_ops) WITH (lists=100);
   CREATE INDEX company_embeddings_company_idx    ON company_embeddings (company);
   CREATE INDEX company_embeddings_doc_date_idx    ON company_embeddings (doc_type, published_at desc);
   ```
4. **embedding 通道**：ollama `bge-m3`（已拉到，实测 dim=1024，端点 `http://127.0.0.1:11434/v1/embeddings`），zh-collector **同源 ollama 172.17.0.1:11434** 复用（不新建服务）
5. **zh-collector API 扩展 2 个路由**（`/svc/app/main.py` 追加在 `if __name__ == "__main__":` 之前，+160 行）：
   - `POST /api/embed/ingest?company=&scope=reports|news|all&news_limit=N`
     - 源库读 `wm.wm.companies`（id→ticker→name_cn/name_en 三选一解析）
     - 源库读 `wm.wm.bg_reports`（markdown + json_doc，按 company_id 关联）
     - 源库读 `wm.wm.zh_news_events`（ticker 数组重叠 `&&`，覆盖 `600519`/`1.600519`/`0.600519` 三种存法）
     - 每条调 `_embed(text)`（bge-m3，900 字截断）→ 写入向量库，先 `DELETE` 同 `(doc_type, ref_id)` 再 `INSERT`（幂等）
     - **坑**：SQL 占位符数 vs 参数数错位 → `IndexError: tuple index out of range`，report 行 9 占位符塞了 10 个参数（多 `EMBED_MODEL, len(vec)`）；news 行同理。重写两行对齐后通过。
   - `GET /api/search?query=&company=&topk=8`
     - `_embed(query)` → 向量库 `ORDER BY embedding <=> q LIMIT topk`，可选 company 限定
     - 返回 `[{company, doc_type, ref_id, title, summary, body, source, published_at, similarity}]`
6. **端到端验证（已通过的）**：
   - 4 份报告灌入 `{'ok': true, 'report': 4, 'news': 0, 'dim': 1024, 10s}` ✅
   - 5 条新闻灌入 `{'ok': true, 'report': 0, 'news': 5}` ✅
   - 检索 1（query="贵州茅台的白酒行业地位和护城河", topk=3）：命中 3 份 report，sim=0.591/0.548/0.526 ✅
   - 检索 2（query="营收和净利润业绩", company=贵州茅台, topk=2）：命中 report 1/4，sim=0.705/0.696 ✅
   - `wm-pgvector` 当前行数：report 4 + news 5 = 9 行，dim 全部 1024 ✅
7. **最终落地（12-01）**：`wm-pgvector` 当前 **34 行**（report 4 + news 30，dim 全部 1024）✅
   混合检索验证（query "提价 新品 渠道 国际化"，topk=5）：5 条按相似度 0.688→0.618 正确混排（news 548275/538515/237359/280339 + report 4）✅
   容器改动已 commit `zhh/zh-collector:0.4` + retag `:latest`（旧 `:0.3` 没有本次 RAG 路由；recreate 用新 tag 才保留）

8. **遗留**：
   - WM 侧无向量检索入口（C.4 方案文档未硬性要求，`company_bg_report` MCP 工具可直接读 `wm.wm.bg_reports`，不强制过 RAG）
   - ~~`wm-pgvector` 容器密码未落 `.env`~~ → **12-01 已落地**：`VECTOR_PG_PASSWORD` 已入 `.env`；`wm-pgvector` 已 docker-compose 化（主 compose `wm-pgvector` 服务，命名卷 `worldmonitor_vector-data`，端口 5433，健康检查 pg_isready），并出一键部署 `deploy/oneclick-up.sh`（见 §十二）
   - 7.8 万条 `zh_news_events` 全量灌库成本高（bge-m3 单条 3-8s），本回合只灌公司相关的 30 条样本

- C.2 MCP 工具（**✅ 12-01 完成**：`api/mcp/registry/company-bg-tools.ts` 落盘并挂进 `TOOL_REGISTRY` 末尾（index.ts import+展开）；`tools/list` 复验 77 工具，`company_bg_report`+`company_bg_list` 末尾两把新刀都在，scope 枚举 full/summary/quotes 正确；单测 7/7 + tsc 0 错。
  **端到端验证（容器内直接跑 _execute，与 HTTP 分发同一执行路径）**：list 返回 3 条真实报告；report 跑出真实 LLM 六层 Markdown（贵州茅台 600519，30.2s，含主体画像/经营/财务/风险/舆情时间线 2026-11-23→11-30/综合评估+数据缺口），md_truncated=369 字切片正确，summary/quotes/full 三种 slice 逻辑均验证通过。
  **修了 zh-collector 一个真 bug**：`bg_report.py:110` `it.get('published_at','')[:10]` 对 psycopg2 的 datetime 对象下标 → `'datetime.datetime' object is not subscriptable`，改为 `hasattr(pa,'strftime')` 取日再拼；已 docker cp 回容器 + docker commit 重打 `zhh/zh-collector:0.3`（旧镜像该 bug 还在，容器 recreate 用新 tag 才不复发）。
  **HTTP 调用现状（非缺陷）**：本实例 MCP 账户 OAuth 未开通，`tools/call` 对所有 70+ 工具统一返回 `-32001 no-account`（company_intel_search/country_brief 同样），与"复用 WM 自带 MCP、只加工具"规格一致——我未碰鉴权；工具注册与执行已验证可用，账户开通后即端到端打通）
- C.4 RAG vector 容器（pg16+vector + embedding；注意本实例 LLM `/api/embeddings` 500 的旧坑，embedding 需 nomic-embed-text 或 Milvus）
- digest 服务端 variant 白名单（§十一.3 遗留）
- 高德瓦片（C.3 规格的装饰项，需外网环境）

## 十二、2026-12-01 会话：Docker 一键部署（Goal 10 + Goal 11 落地）

> 用户指令："总结归纳目前的处理问题，并做好新的docker部署的工作，以后可能要一键部署"
> 焦点：把 C.4 手动产物 wm-pgvector 纳入 compose、出一键部署。

### 1. 交付物（全部落盘 + 验证）
- `docker-compose.yml` 新增 `wm-pgvector` 服务：pg16 + pgvector:pg16（daocloud 镜像）、命名卷 `worldmonitor_vector-data`、宿主端口 **5433:5432**、`vector_db` 网络段（挂到 `worldmonitor_default` 网桥，zh-collector 靠 DNS `wm-pgvector:5432` 解析）、健康检查 `pg_isready -U postgres -d wm`、`environment: POSTGRES_DB=wm / POSTGRES_PASSWORD=${VECTOR_PG_PASSWORD} / TZ=Asia/Shanghai`。
- `.env` 落键：`VECTOR_PG_PASSWORD`（从 shell env `WM_VECTOR_PG_PASSWORD` 迁来，值不变，8 位），compose 直接引用。
- `deploy/rag/001_vector_schema.sql`：幂等建 schema/扩展/表/索引（`CREATE EXTENSION IF NOT EXISTS vector` + `company_embeddings` + ivfflat + company + doc_date 三索引），可重复执行；首启经 `docker-entrypoint-initdb.d` 自动挂载执行。
- `deploy/oneclick-up.sh`（157→ ~175 行，`bash -n` 通过）：一键部署。
- `deploy/oneclick-down.sh`：一键停（保留所有卷）。

### 2. 一键部署脚本设计
- **前置检查**：docker / .env / 5 个必需要件（REDIS_PASSWORD REDIS_TOKEN WM_SESSION_SECRET RELAY_SHARED_SECRET **VECTOR_PG_PASSWORD**）/ 源库容器 `postgres`。
- **wm-pgvector 状态判定三分支**：
  - `ok`：已存在 + 健康 + 已挂命名卷 → 不动（快速路径，幂等）。
  - `migrate`：已存在 + 健康 + 挂匿名卷（旧手动 docker run）→ `pg_dump --data-only` → 临时容器（命名卷）→ `psql` 灌入 → 移除旧容器 → 清理临时容器。**纯数据迁，无 DDL 冲突**。
  - `fresh`：不存在 → `up -d` 全新起，initdb 自动建表。
- **3b 密码对齐**（关键修复）：每次部署都 `ALTER ROLE postgres PASSWORD '<.env 值>'`，经本地 socket（peer 认证）连入、用 `NPW` 环境传新值——**规避"用新密码连不上旧密码实例"的死锁**。这是本轮踩的最大坑：initdb 只在空数据目录设一次 `POSTGRES_PASSWORD`，之后改 env 不会同步角色密码，导致 zh-collector 用 `.env` 连接报 `FATAL: password authentication failed`。
- **健康校验**：worldmonitor :3000 (200) / redis-rest :8079 / zh-collector :8081 /api/health (200) / wm-pgvector pg_isready / 源库 `wm.wm.bg_reports` 可达。
- **RAG 冒烟**：`/api/search?query=%E7%99%BD%E9%85%92&topk=1` 返回真实条目 + 向量总数。
- **可选 `--ingest <公司名>`**：顺带灌库；**`--rebuild`**：强制重建两个自建镜像。
- **`--help`**：打印头部注释。

### 3. 踩的坑（本轮新增，防重犯）
- **角色密码漂移**（最关键）：手动 `docker run` 时 `POSTGRES_PASSWORD` 与后来写进 `.env` 的值不一致 → zh-collector 连不上。解法：`ALTER ROLE` 用 **peer 认证**连（不依赖密码）+ `NPW` 变量传值，而非 `PGPASSWORD=<新值> psql`（后者会拿新密码去连旧密码实例 → 本身失败）。
- **`pg_dump --clean` + 恢复**：`--clean` 生成 `DROP INDEX` 语句，灌到 schema 相同的新库会报索引不存在/重复建。改用 **`--data-only --no-owner -t company_embeddings`**（纯 COPY，零 DDL）→ 干净恢复。
- **compose 不支持 shell 语法** `${VAR:-default}`（YAML 解析层就炸）。解法：去掉内联默认值，脚本前置检查已保证值存在。
- **卷命名约定**：独立 `docker run` 起的容器卷名 `vector-data`；compose 起来是 `worldmonitor_vector-data`（project 前缀）。脚本用 `grep -qE 'vector-data'` 宽松匹配两者，判定"已挂命名卷"才走 ok 快速路径。
- **redis-rest 容器名带 hash 前缀**（`9f1d2c2deeba_worldmonitor-redis-rest`）：早期某种 compose 调用产物；`docker compose ps` 仍正确按 service 追踪它，非 bug。oneclick 脚本的"已运行 n/6"计数正则改为宽松匹配（`worldmonitor(-ais-relay|-redis|-redis-rest)?$`）以涵盖这种前缀。

### 4. 数据与安全
- `wm-pgvector` 34 行向量（report 4 + news 30, dim 1024）全程保全（迁移前后 `count(*)` 一致）。
- `VECTOR_PG_PASSWORD` 已持久化到 `.env`（重启不再丢）。
- 全部 6 容器（worldmonitor / ais-relay / redis / redis-rest / wm-pgvector / zh-collector）均 compose 编排、`Up (healthy)`，`docker compose ps` 正确列出 6 服务。

### 5. 使用方式
```
./deploy/oneclick-up.sh                   # 常规：幂等启动/更新 + 六项健康校验 + RAG 冒烟
./deploy/oneclick-up.sh --rebuild         # 代码改动后强制重建 worldmonitor + zh-collector 镜像
./deploy/oneclick-up.sh --ingest 贵州茅台 # 顺带灌库
./deploy/oneclick-down.sh                 # 停止（保留 redis + 向量卷）
```
外部依赖（宿主侧前置）：源库 `postgres`（:5432）、ollama（:11434，含 bge-m3 与 qwen3.8:27b）。两者需先启动，脚本会检查 `docker ps | grep -q postgres`。

### 6. 待办/边界
- 78k 条 `zh_news_events` 全量灌库仍未做（成本高，按需单公司灌）。
- WM 前端无向量检索入口（产品层，MCP `company_bg_report` 直读源库，不强制过 RAG）。
- `list-feed-digest.ts:137` VALID_VARIANTS 补 chinese-commercial（低优先，§十一.3 遗留）。

## 十三、2026-12-02 会话：数据源可用性全面盘点（Goal「哪些数据源可用/不可用」）

### 1. 交付物
- `docs/data-source-availability.md` — 完整盘点文档（分类清单 + 判定方法 + 复现脚本）。
- 本条 devLog §十三（结论摘要）。

### 2. 判定口径（最关键，防误判）
- **主面板 feed 的权威链路**是 worldmonitor 服务端代理 `/api/rss-proxy?url=…`（`src/utils/proxy.ts:36` `rssProxyUrl`），判定 = 该端点 HTTP 状态 + body 是否含真实 `<item>`/`<entry>`。
- **不能按容器裸连上游判定**：容器内 `fetch`/`curl` 直连国外域名（含 hnrss.org、bbcfds、ft.com）普遍 `ETIMEDOUT`（本机出口受限），≠ 该源不可用。裸连只是网络层信号，代理路径才是结论依据。
- **中国源**判定 = `wm.wm.zh_news_events` 近 N 分钟 DB 入库增量 + 上游可达（HTTP 码不可靠）。
- 早期教训：曾把 `items=0` 误当「失败」，实为正则/Atom(`<entry>`) 计数问题 + 代理超时混判。

### 3. 实测结论
- ✅ **可用（本机可跑）**：中国商业三源（东财 ~1.2 条/分、财联社 ~0.3 条/分、微博 ~1.0 条/分，全实时）；科技/商业 RSS 经代理 200 且 body 完整（HN / Verge / CNBC / TechCrunch / MIT Tech Review）；安全/地缘（krebsonsecurity / gdeltproject）；金融/政府 API（yahoo / sec / eia / whitehouse，可达）；CARTO 地图瓦片；本地 6 容器全 healthy + PG + Redis + pgvector。
- ⚠️ **代理内超时**（本机 13s 阈值，海外「慢/重」源共性）：BBC World / Financial Times / Guardian。
- ❌ **系统性缺口（最大单点风险）**：**GNews 代理** `news.google.com/rss/search` — `feeds.ts` 共 728 feed，其中 **358 条（49%）走 GNews**，本机**全组 /api/rss-proxy 13s 超时**，容器裸连亦 ETIMEDOUT（3 重试全挂）。影响 AP/Reuters/CNN/Kyiv Independent 及所有「仅收录于 GNews、无原生 RSS」的区域媒体。
- ❌ 其余受限：OSM/高德瓦片（超时/延后）、weatherapi（需 key 默认无）。

### 4. 数据点（12-02 快照）
- `wm.wm.zh_news_events` 78,481 条（weibo 45,965 / eastmoney 23,694 / cls 11,344）；`source_health` 表存在但**空**（采集器未写快照，不影响数据流）。
- `wm-pgvector / public / company_embeddings` 34 行（report 4 + news 30, dim1024, 3 索引）。
- feeds.ts 728 feed：GNews 358 (49%) / 直连原生 370。

### 5. 边界 / 后续
- 本盘点是「**网络可达性 + 应用代理链路**」口径；不含各面板对上游的业务解析质量（属功能验证，另做）。
- GNews 代理是本机环境下 feed 覆盖率的决定性因素；若需本机全量 feed，需另行解决到 `news.google.com` 的出口（或走海外代理/降级到直连源优先）。
- 78k 全量灌向量库仍未做（成本高，按需单公司灌）。

### 6. 根因深挖（12-02 续，防"当成代码 bug 修"的误判）
- **relay 真相**：`api/rss-proxy.js` 的降级链是 `direct → fetchViaRailway`。但本地部署 `WS_RELAY_URL = http://ais-relay:3004`（**同机容器**，出口与 worldmonitor 同网），**不是** 公共部署里的 Railway 海外出口。所以本机 `direct→relay` 这条降级链**救不回** GNews/BBC/FT——relay 自己打 `news.google.com` 也全 502（已用 ais-relay 自带 curl 直打 `localhost:3004/rss` 验证，GNews/BBC/FT 全 502）。
- **判定钉死（3 处独立探针同结论）**：
  1. `worldmonitor` 容器裸连 `news.google.com` → 3 重试全 `ETIMEDOUT`（DNS 解析成 NAT64 合成地址 `64:ff9b::`，真实 Google IP 不可达）。
  2. 应用权威链路 `/api/rss-proxy?url=<GNews>` → 13s/20s 超时。
  3. relay 端点 `ais-relay:3004/rss?url=<GNews>` → 502。
  - 三处全断 ⇒ **这是本机网络出口硬限制，非代码 bug**；公共部署（Railway 海外 relay）应正常。**别按"修代码"走，方向应是出口/relay 配置**。
- **可落地缓解**（若需本机全量 feed，三选一）：
  - A. 给 `ais-relay` 换一个有海外出口的 relay（公共 `WS_RELAY_URL`），保持降级链不变——**最小改动，推荐**。
  - B. 对 GNews/慢源在本地侧挂透明代理（`https_proxy`）后重启容器。
  - C. 降级到"直连源优先"：只拉本机可通的 370 条原生 RSS，舍弃 GNews 358 条（数据缺口换稳定性）。
- **结论**：本机环境下 **49%（GNews）feed + BBC/FT/Guardian 直连源 = 系统性不可用（出口限制）**；其余（中国三源 / 科技·商业 RSS / 安全·地缘 / 金融·政府 / 本地栈）全部可用。

### 7. C 方案执行记录（12-03，用户拍板 C，已落地并验证）
- **形态**：构建期 kill-switch（非运行时过滤）——不可达源**不发起任何网络请求**，比"直连源优先"更省。
- **改动 4 处**：
  1. `src/config/rss-unreachable.ts`（新增）：`isFeedUnreachable(url)`，build 期折叠 `VITE_RSS_DROP_UNREACHABLE==='true'` 为死常量；白名单 7 个 hostname：`news.google.com` / `feeds.bbci.co.uk` / `www.bbc.com` / `ft.com` / `www.ft.com` / `theguardian.com` / `www.theguardian.com`（覆盖 358 GNews + 17 BBC/FT/Guardian）。
  2. `src/services/rss.ts`：`fetchFeed()` 唯一 fetch 收口，URL 解析后 `if (isFeedUnreachable(url)) return []`（country-coverage 的 GNews feed 同走此收口，一并覆盖）。
  3. `Dockerfile`：`ARG RSS_DROP_UNREACHABLE=""`（默认 OFF，公共部署零影响）+ `ENV VITE_RSS_DROP_UNREACHABLE` 注入 `vite build`。
  4. `docker-compose.yml` build args 透传 `RSS_DROP_UNREACHABLE: "${RSS_DROP_UNREACHABLE:-}"`；`.env` 已设 `true`。
  - 附：`src/vite-env.d.ts` ImportMetaEnv 补声明；构建首败 TS6133（误加 `feed-resolution.ts` import 未用）已清。
- **验证**：
  - 镜像 `363174fe5f07` 构建成功；`oneclick-up.sh` 全栈 6/6 healthy，RAG 冒烟过（茅台 1 命中）。
  - bundle `yielding-work-queue-Bm_zKHQC.js` 内有 `new Set(["news.google.com","feeds.bbci.co.uk","www.bbc.com","ft.com","www.ft.com","theguardian.com","www.theguardian.com"])` 字面量 → 未被死代码消除 → 开关编译为启用态（若 OFF，整个 Set 会被 DCE 掉）。
- **回退**：`.env` 的 `RSS_DROP_UNREACHABLE` 置空 + `docker compose build worldmonitor` 重建 = 全源恢复，零代码改动。A/B（海外 relay / 透明代理）日后接通时同样操作即可恢复。
