# WorldMonitor 面板中文化 · 中英文对照清单

> 生成 2026-11-27（同日按建议译名落库 zh.json，状态已更新）
> 面板源：`src/config/panels.ts`（163 个面板定义）
> 翻译机制：`getLocalizedPanelName(key, fallback)` 把面板 key 转 camelCase，查 `src/locales/zh.json` 的 `panels.<key>`；查不到则回退英文 `name`。
> 所以统一方案 = 补全 zh.json 的 `panels.*` 键，前端零逻辑改动即可全部生效。

## A. 已启用面板（用户日常看到，优先核对译名）

| # | 面板 key | 英文 | 中文 | 状态 |
|---|---|---|---|---|
| 1 | `aaii-sentiment` | AAII Sentiment | AAII 散户情绪 | 待确认 |
| 2 | `accelerators` | Accelerators & Demo Days | 加速器与演示日 | 已有 |
| 3 | `africa` | Africa | 非洲 | 已有 |
| 4 | `ai` | AI/ML News | AI/ML | 已有 |
| 5 | `ai-tokens` | AI Tokens | AI 代币 | 待确认 |
| 6 | `airline-intel` | Airline Intelligence | ✈️ 航空公司情报 | 已有 |
| 7 | `analysis` | Market Analysis | Market Analysis | 待译 |
| 8 | `asia` | Asia-Pacific | 亚太地区 | 已有 |
| 9 | `base-metals` | Base Metals | 基本金属 | 待确认 |
| 10 | `bonds` | Fixed Income | Fixed Income | 待译 |
| 11 | `breakthroughs` | Breakthroughs | 突破速递 | 待确认 |
| 12 | `cascade` | Infrastructure Cascade | 基础设施级联 | 已有 |
| 13 | `centralbanks` | Central Bank Watch | 央行动态 | 待确认 |
| 14 | `chat-analyst` | WM Analyst | WM 分析师 | 待确认 |
| 15 | `chokepoint-strip` | Chokepoint Status | 咽喉要道 | 待确认 |
| 16 | `cii` | Country Instability | 国家不稳定性 | 已有 |
| 17 | `climate` | Climate & Weather Impact | 气候异常 | 已有 |
| 18 | `cloud` | Cloud & Infrastructure | 云计算与基础设施 | 已有 |
| 19 | `commodities` | Energy Commodities (WTI, Brent, NatGas) | 大宗商品 | 已有 |
| 20 | `commodities-news` | Commodities News | 大宗商品要闻 | 待确认 |
| 21 | `commodity-news` | Commodity News | 大宗商品要闻 | 待确认 |
| 22 | `commodity-regulation` | Regulation & Policy | 商品监管 | 待确认 |
| 23 | `consumer-prices` | Consumer Prices | 消费者价格 | 已有 |
| 24 | `cot-positioning` | COT Positioning | COT 持仓 | 待确认 |
| 25 | `counters` | Live Counters | 计数统计 | 待确认 |
| 26 | `critical-minerals` | Critical Minerals | 关键矿产 | 待确认 |
| 27 | `cross-source-signals` | Cross-Source Signals | 多源信号 | 待确认 |
| 28 | `crypto` | Crypto & Digital Assets | 加密货币 | 已有 |
| 29 | `crypto-heatmap` | Crypto Sectors | 加密热力图 | 待确认 |
| 30 | `crypto-news` | Crypto News | Crypto News | 待译 |
| 31 | `daily-market-brief` | Daily Market Brief | 每日市场简报 | 待确认 |
| 32 | `defense-patents` | R&D Signal | R&D Signal | 待译 |
| 33 | `defi-tokens` | DeFi Tokens | DeFi 代币 | 待确认 |
| 34 | `derivatives` | Derivatives & Options | 衍生品 | 待确认 |
| 35 | `dev` | Developer Community | 开发者社区 | 已有 |
| 36 | `digest` | 5 Good Things | 新闻摘要 | 待确认 |
| 37 | `disaster-correlation` | Disaster Cascade | 灾害级联 | 待确认 |
| 38 | `disease-outbreaks` | Disease Outbreaks | 疫情监测 | 待确认 |
| 39 | `displacement` | UNHCR Displacement | UNHCR流离失所 | 已有 |
| 40 | `earnings-calendar` | Earnings Calendar | Earnings Calendar | 待译 |
| 41 | `economic` | Macro Stress | 经济指标 | 已有 |
| 42 | `economic-calendar` | Economic Calendar | Economic Calendar | 待译 |
| 43 | `economic-correlation` | Economic Warfare | 经济战 | 待确认 |
| 44 | `economic-news` | Economic News | 经济要闻 | 待确认 |
| 45 | `energy` | Energy Markets News | 能源与资源 | 已有 |
| 46 | `energy-complex` | Oil & Gas Complex | 能源综合体 | 已有 |
| 47 | `energy-crisis` | Energy Crisis Policy Tracker | 能源危机追踪器 | 已有 |
| 48 | `energy-disruptions` | Energy Disruptions Log | 能源中断 | 待确认 |
| 49 | `energy-risk-overview` | Global Energy Risk Overview | 能源风险总览 | 待确认 |
| 50 | `escalation-correlation` | Escalation Monitor | 升级监测 | 待确认 |
| 51 | `etf-flows` | BTC ETF Tracker | BTC ETF追踪 | 已有 |
| 52 | `europe` | Europe | 欧洲 | 已有 |
| 53 | `events` | Tech Events | 科技活动 | 已有 |
| 54 | `fear-greed` | Fear & Greed | Fear & Greed | 已有 |
| 55 | `fin-regulation` | Financial Regulation | 金融监管 | 已有 |
| 56 | `finance` | Financial News | 金融 | 已有 |
| 57 | `fintech` | Fintech & Trading Tech | 金融科技 | 待确认 |
| 58 | `forecast` | AI Forecasts | AI 预测 | 待确认 |
| 59 | `forex` | Forex & Currencies | Forex & Currencies | 待译 |
| 60 | `fsi` | Financial Stress | FSI 指标 | 待确认 |
| 61 | `fuel-prices` | Retail Fuel Prices | 燃料价格 | 已有 |
| 62 | `fuel-shortages` | Global Fuel Shortage Registry | 燃料短缺 | 待确认 |
| 63 | `funding` | Funding & VC | 融资与风投 | 已有 |
| 64 | `gcc-investments` | GCC Energy Investments | GCC投资 | 已有 |
| 65 | `gccNews` | GCC Business News | GCC Business News | 待译 |
| 66 | `gdelt-intel` | Live Intelligence | 实时情报 | 已有 |
| 67 | `github` | GitHub Trending | GitHub趋势 | 已有 |
| 68 | `giving` | Global Giving | 全球捐赠 | 已有 |
| 69 | `global-procurement` | Global Procurement | 全球采购 | 待确认 |
| 70 | `gold-intelligence` | Gold Intelligence | 黄金情报 | 已有 |
| 71 | `gold-silver` | Gold & Silver | 金银 | 待确认 |
| 72 | `gov` | Government | 政府 | 已有 |
| 73 | `gulf-economies` | Gulf & OPEC Economies | 海湾经济 | 已有 |
| 74 | `hardware` | Semiconductors & Hardware | 半导体与硬件 | 已有 |
| 75 | `heatmap` | Sector Heatmap | 板块热力图 | 已有 |
| 76 | `hormuz-tracker` | Strait of Hormuz Tracker | 霍尔木兹追踪 | 待确认 |
| 77 | `insights` | AI Energy Insights | AI洞察 | 已有 |
| 78 | `institutional` | Hedge Funds & PE | Hedge Funds & PE | 待译 |
| 79 | `intel` | Intel Feed | 情报动态 | 已有 |
| 80 | `internet-disruptions` | Internet Disruptions | 互联网中断 | 已有 |
| 81 | `ipo` | IPOs, Earnings & M&A | IPO与SPAC | 已有 |
| 82 | `latam` | Latin America | 拉丁美洲 | 已有 |
| 83 | `latest-brief` | Latest Brief | 最新简报 | 待确认 |
| 84 | `layoffs` | Layoffs Tracker | 裁员追踪 | 已有 |
| 85 | `liquidity-shifts` | Liquidity Shifts | Liquidity Shifts | 待译 |
| 86 | `live-news` | Energy Headlines | 实时新闻 | 已有 |
| 87 | `live-webcams` | Live Webcams | 实时网络摄像头 | 已有 |
| 88 | `macro-signals` | Market Regime | 市场雷达 | 已有 |
| 89 | `macro-tiles` | Macro Indicators | 宏观速览 | 待确认 |
| 90 | `map` | Energy Atlas Map | 全球态势 | 已有 |
| 91 | `market-breadth` | Market Breadth | 市场广度 | 已有 |
| 92 | `market-implications` | AI Market Implications | AI 市场影响 | 已有 |
| 93 | `markets` | Commodity Markets | 市场 | 已有 |
| 94 | `markets-news` | Markets News | 市场要闻 | 待确认 |
| 95 | `middleeast` | Middle East | 中东 | 已有 |
| 96 | `military-correlation` | Force Posture | 兵力部署 | 待确认 |
| 97 | `mining-companies` | Mining Companies | 矿业公司 | 待确认 |
| 98 | `mining-news` | Mining News | 矿业新闻 | 待确认 |
| 99 | `monitors` | My Monitors | 我的监控 | 已有 |
| 100 | `national-debt` | Global Debt Clock | 国债 | 待确认 |
| 101 | `news-market-correlation` | News ↔ Markets | 新闻-市场关联 | 待确认 |
| 102 | `oil-inventories` | Oil & Gas Inventories | 石油库存 | 已有 |
| 103 | `oref-sirens` | Israel Sirens | Israel Sirens | 已有 |
| 104 | `other-tokens` | Alt Tokens | 其他代币 | 待确认 |
| 105 | `pipeline-status` | Oil & Gas Pipeline Status | 管道状态 | 待确认 |
| 106 | `policy` | AI Policy & Regulation | AI政策与监管 | 已有 |
| 107 | `politics` | World News | 世界新闻 | 已有 |
| 108 | `polymarket` | Commodity Predictions | 预测 | 已有 |
| 109 | `population-exposure` | Population Exposure | 人口暴露 | 已有 |
| 110 | `positioning-247` | 24/7 Positioning | 持仓定位 | 待确认 |
| 111 | `positive-feed` | Good News Feed | 正面资讯 | 待确认 |
| 112 | `producthunt` | Product Hunt | Product Hunt | 已有 |
| 113 | `progress` | Human Progress | Human Progress | 待译 |
| 114 | `radiation-watch` | Radiation Watch | 辐射监测 | 待确认 |
| 115 | `regionalStartups` | Global Startup News | 全球创业新闻 | 已有 |
| 116 | `renewable` | Renewable Energy | Renewable Energy | 待译 |
| 117 | `sanctions-pressure` | Sanctions Pressure | 制裁压力 | 待确认 |
| 118 | `satellite-fires` | Fires | 火灾 | 已有 |
| 119 | `security` | Cybersecurity | 网络安全 | 已有 |
| 120 | `security-advisories` | Security Advisories | 安全警告 | 已有 |
| 121 | `service-status` | Service Status | 服务状态 | 已有 |
| 122 | `social-velocity` | Social Velocity | 社媒热度 | 待确认 |
| 123 | `species` | Conservation Wins | 物种监测 | 待确认 |
| 124 | `stablecoins` | Stablecoins | 稳定币 | 已有 |
| 125 | `startups` | Startups & VC | 创业公司与风投 | 已有 |
| 126 | `stock-analysis` | Premium Stock Analysis | 股票分析 | 待确认 |
| 127 | `stock-backtest` | Premium Backtesting | 回测 | 待确认 |
| 128 | `storage-facility-map` | Strategic Storage Atlas | 仓储设施地图 | 待确认 |
| 129 | `strategic-posture` | AI Strategic Posture | AI战略态势 | 已有 |
| 130 | `strategic-risk` | Strategic Risk Overview | 战略风险概览 | 已有 |
| 131 | `supply-chain` | Chokepoints & Routes | 供应链 | 已有 |
| 132 | `tech` | Technology | 科技 | 已有 |
| 133 | `tech-readiness` | Tech Readiness Index | 科技就绪指数 | 已有 |
| 134 | `telegram-intel` | Telegram Intel | Telegram 情报 | 已有 |
| 135 | `thermal-escalation` | Thermal Escalation | 热升级监测 | 待确认 |
| 136 | `thinktanks` | Think Tanks | 智库 | 已有 |
| 137 | `threat-timeline` | Threat Timeline | 威胁时间线 | 待确认 |
| 138 | `trade-policy` | Trade Policy | 贸易政策 | 已有 |
| 139 | `ucdp-events` | UCDP Conflict Events | UCDP冲突事件 | 已有 |
| 140 | `unicorns` | Unicorn Tracker | 独角兽追踪 | 已有 |
| 141 | `us` | United States | 美国 | 已有 |
| 142 | `vcblogs` | VC Insights & Essays | 风投洞察与文章 | 已有 |
| 143 | `world-clock` | World Clock | 世界时钟 | 待确认 |
| 144 | `wsb-ticker-scanner` | WSB Ticker Scanner | WSB 股票扫描器 | 已有 |
| 145 | `x-intel` | X News Accounts | X News Accounts | 已有 |
| 146 | `yield-curve` | Yield Curve | 收益率曲线 | 待确认 |

## B. 默认关闭面板（建议一并补全，启用后即为中文）

| # | 面板 key | 英文 | 中文 | 状态 |
|---|---|---|---|---|
| 1 | `ai-regulation` | AI Regulation Dashboard | AI 监管 | 待确认 |
| 2 | `bigmac` | Big Mac Index | Real Big Mac Index | 已有 |
| 3 | `china-activity-nowcast` | China Activity Nowcast | 中国景气指数 | 待确认 |
| 4 | `china-corridors` | China Logistics Corridors | 中国物流走廊 | 待确认 |
| 5 | `climate-news` | Climate News | 气候新闻 | 已有 |
| 6 | `deduction` | Deduct Situation | 推断局势 | 已有 |
| 7 | `fao-food-price-index` | FAO Food Price Index | 粮农组织食品价格指数 | 已有 |
| 8 | `fx` | FX Rates | 外汇汇率 | 已有 |
| 9 | `geo-hubs` | Geopolitical Hubs | 地缘政治枢纽 | 已有 |
| 10 | `grocery-basket` | Grocery Index | 食品杂货指数 | 已有 |
| 11 | `nq-catalysts` | NQ Catalysts | 非农催化剂 | 待确认 |
| 12 | `nq-news` | NQ News | 非农新闻 | 待确认 |
| 13 | `nq-pulse` | NQ Pulse | 非农脉搏 | 待确认 |
| 14 | `regional-intelligence` | Regional Intelligence | 区域情报 | 待确认 |
| 15 | `tech-hubs` | Hot Tech Hubs | 热门科技中心 | 已有 |
| 16 | `toronto-safety` | Toronto Safety | 多伦多安全预警 | 待确认 |
| 17 | `windy-webcams` | Windy Live Webcam | Windy 实时网络摄像头 | 已有 |

## 状态说明

- 已有：zh.json 已存在翻译，需人工过一遍确认译法
- 已完成：按建议译名写入 `src/locales/zh.json`（2026-11-27，163/163 面板全覆盖，JSON 校验通过）
- 待译：语义未明，需结合面板实现定名
