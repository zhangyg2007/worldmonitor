# WorldMonitor Demo Mock 数据设计文档

> 定位：公司 Demo，**不接商务接口**，用样例数据把开发打通、面板填满、报告跑通
> 原则：① mock 数据的 **schema 必须等于真实 API 的 schema**，Demo→商务只换"数据源适配器"，不动产品代码
> ② 交叉核验字段（多源一致性）是背调产品的卖点，mock 必须把"多源同实体"结构造出来
> ③ 数据量级：够演示、别太大（单源 50~500 条，全量 < 20MB）
> ④ 合规红线：mock 公司名 **一律虚构**（用"XX科技有限公司"式命名 + 随机 USCC），**不采集真实企业数据填充**——演示时若被识破真实数据会立刻变成 PIPL/数据合规风险

---

## 1 架构：mock 数据如何进入系统

```
                        ┌────────────────────────────────────┐
 真实商务接口（预留）     │      适配器层（唯一要换的口子）        │
 天眼查/企查查 API ──────►│  adapters/                          │
 ACLED/UCDP API  ───────►│   dd-adapter.ts  （背调实体/风险）   │
 FRED API        ───────►│   sec-adapter.ts （安全/地缘事件）   │
                         │   src: 'mock' | 'tiangua' | 'api'  │
                         └──────────────┬─────────────────────┘
                                        │ 统一 DTO（见 §3）
                                        ▼
              postgres 表（yuxi 库） + redis 缓存
              （现有 server/_shared/* 的写入路径直接复用）
                                        ▼
         MCP source-tools → LLM 报告（qwen3.8:27b）
                                        ▼
                 前端面板（scorecard / sanctions / 背调）
```

**核心决策**：mock 不旁路，走**正规入库链路**（`server/worldmonitor/scorecard/`、`sanctions/`、`conflict/` 已有的写入函数），这样 Demo 验出来的正是商务上线后的链路。只有 `adapters/` 是新增的薄层（~3 文件，每文件 < 200 行）。

**环境开关**（`.env.local` 追加）：
```
DD_DATA_SOURCE=mock          # mock | tiangua | qichacha
SEC_DATA_SOURCE=mock         # mock | acled | ucdp
MOCK_SEED_FILE=mock-data/seed.jsonl   # 默认种子文件路径
MOCK_REGEN_EVERY_MS=0        # 0=固定；>0=每次请求重新采样（演示"数据在动"）
```

---

## 2 两个产品的数据需求分解

### 2.1 产品 B：本地公司背调（mock 重点）

一次背调查询（输入 = 公司名或 USCC）需要返回的数据族：

| 数据族 | 内容 | 真实源（预留） | mock 生成方式 | 量 |
|---|---|---|---|---|
| `entity.base` | 工商基础：名称/USCC/法人/注册资本/成立日/行业/地址/股东（前 10）/主要人员 | 天眼查 v3_basic | 模板 + 随机组合池 | 每实体 1 条 |
| `entity.risk` | 风险标签：失信/被执行/限消/经营异常/行政处罚/股权出质/土地抵押 | 天眼查 v3_risk + 企查查 | 按"风险档"抽样注入 | 每实体 0~8 条 |
| `entity.legal` | 司法风险：裁判文书（案号/案由/金额/时间）、开庭、立案 | 天眼查 v3_legal | 模板填充 | 每实体 0~20 条 |
| `entity.related` | 关联图谱：对外投资/分支机构/股权出质/担保圈（2~3 层） | 天眼查 graph | 图模板（星型/链式/环） | 每实体 2~15 节点 |
| `entity.sanction` | 制裁/负面名单（对接产品 A 的 sanctions 筛查） | OpenSanctions | 从开源清单摘 + 虚构 | 每实体 0~2 条 |
| `xcheck.diff` | **交叉核验差异表**：天眼查 vs 企查查同字段对比 | 两家 API | 故意制造 1~3 处可控差异 | 每实体 1 张 |

**mock 公司池分层**（每档 3~5 家，共 20~30 家虚构公司）：
- **A 档（干净）**：无风险，工商齐全 → 演示"通过"路径
- **B 档（轻微异常）**：经营异常 1 条 + 处罚 1 条 → 演示"黄色标记"
- **C 档（高危）**：失信 + 被执行 + 限消 + 股权出质 + 关联环担保 → 演示"红色拦截 + 雷达图"
- **D 档（跨境）**：涉制裁名单命中（虚构实体）→ 演示产品 A×B 联动
- **E 档（同名干扰）**：与 A/B 档同名的异地公司 → 演示实体消歧

### 2.2 产品 A：海外安全（mock 重点）

| 数据族 | 内容 | 真实源（预留） | mock 生成方式 |
|---|---|---|---|
| `event.conflict` | 冲突事件：时间/地点(经纬度)/actor1/actor2/type(1-6)/ casualties | ACLED | `acled_offline` 真实样本脱敏 + 虚构补量 |
| `event.sanction` | 制裁事件：发起方/目标/措施/日期 | UCDP + OFAC | 开源清单抽样 |
| `indicator.macro` | 宏观：CPI/利率/汇率/油运运价，按国家 | FRED | FRED 离线包真实数据（有就复用，没有再虚构） |
| `indicator.fleet` | 船位/航班（供应链在途资产） | AISSTREAM/OpenSky | 虚构 MMSI/航班号 + 真实航线 |
| `score.geo` | 地缘风险评分（国家级） | LLM 综合 | 公式：冲突密度 40% + 制裁 25% + 宏观 20% + 供应链 15%（公式进 mock 元数据，报告里可引用） |

**国家池**（覆盖 Demo 叙事线）：中国、美国、欧盟(德)、俄罗斯、伊朗、以色列、沙特、印度、日本、东南亚 2 国（新/印尼/越 3 选 2）+ 拉美 1 国。

---

## 3 统一 Schema（DTO，mock 与真实共用）

### 3.1 背调实体 `DDEntity`
```ts
{
  schema: 'wm/dd-entity@1',
  id: 'mock_dd_<uscc>',              // 稳定 id；真实源用 USCC
  name_cn: '某某新材料科技（山东）有限公司',
  uscc: '91370000MA3CXXX0XX',         // 18 位，mock 用占位规则（MA3C 前缀避免撞上真实 USCC 校验位）
  name_en: null,
  legal_rep: '张××',                  // 双字姓氏 + × 遮蔽
  registry: '济南市市场监督管理局',
  est_date: '2014-06-12',
  reg_capital_cny: 50_000_000,
  status: '存续' | '注销' | '吊销',
  industry: 'C39 计算机通信电子',
  address: '山东省济南市历城区××路 128 号',
  shareholders: [{name, pct, amount_cny}],     // ≤10
  executives:  [{name, post}],
  source: 'mock' | 'tiangua' | 'qichacha',
  fetched_at: '2026-09-23T10:00:00Z',
  xcheck_diffs: [                       // ★ 交叉核验
    {field: 'reg_capital_cny', a: {src:'tiangua', v:50_000_000}, b: {src:'qichacha', v:52_500_000}, grade:'minor'},
    {field: 'shareholders[0].pct', a: {src:'tiangua', v:61}, b: {src:'qichacha', v:58}, grade:'major'},
  ],
}
```

### 3.2 背调风险 `DDRiskHit`
```ts
{
  schema: 'wm/dd-risk@1',
  entity_id: 'mock_dd_<uscc>',
  type: 'dishonest'|'judgment_debtor'|'consumption_ban'|'abnormal_ops'|'admin_penalty'|'equity_pledge'|'land_mortgage',
  court: '济南市中级人民法院',
  case_no: '(2026) 鲁 01 执 1234 号',       // 案号模板生成
  amount_cny: 8_300_000,
  date: '2026-03-18',
  status: '履行中'|'未履行',
  raw: {...},                            // 保留原始结构，商务切换时字段映射可审计
}
```

### 3.3 安全事件 `SecEvent`
```ts
{
  schema: 'wm/sec-event@1',
  id: 'mock_sec_<hash(country+date+seq)>',
  type: 'conflict',                      // conflict | sanction | macro | fleet
  acled_type: 3,                         // 1-6；sanction 时 null
  date: '2026-08-02',
  location: {name:'某省港口', lat: 31.23, lng: 121.47},
  actors: [{name(脱敏), country, type:'state'|'militia'|'corp'}],
  casualties: {killed: 12, wounded: 40},
  geo_risk_score_delta: 1.8,             // 该事件对国别风险分的贡献
  source: 'mock'|'acled'|'ucdp',
  evidence_ref: 'mock-seed#e102',        // 可回溯到 seed 文件行号
}
```

### 3.4 宏观指标 `MacroPoint`
```ts
{ schema:'wm/macro@1', country:'US', series:'CPIAUCSL', date:'2026-08-01',
  value: 306.42, unit:'index(1982-84=100)', source:'fred-offline'|'mock', lag_days:45 }
```

### 3.5 交叉核验元数据（演示"核验能力"的核心）
```ts
{ schema:'wm/xcheck@1',
  entity_id, checked_at, 
  sources: [{name:'天眼查', version:'v3', fields_covered:38, latency_ms:412},
            {name:'企查查',  version:'v2', fields_covered:35, latency_ms:530}],
  diff_count: {major:1, minor:2, info:3},
  verdict: 'consistent'|'minor_divergence'|'material_divergence',
  resolution: '以 A 为主（注册资本以工商登记为准；持股以最新股权出质信息为准）' }
```

---

## 4 生成规则与质量控制

### 4.1 生成器输入（seed.jsonl，人工审过的"剧本"）
每行一个实体/事件模板，带 `tier`(A~E)、`narrative`（演示话术，如"该实体处于担保环中心"）、`diff_plan`（故意差异清单）。**生成器只负责填充，不发明叙事**——防止 mock 数据"自嗨"。

### 4.2 可控性
- **确定种子**：`MOCK_SEED=42` 固定伪随机，同一实体每次演示返回**完全一致**的数据（客户问起"数据从哪来"时不会前后矛盾）
- **差异注入受控**：每家"有差异"公司的差异清单写死在 diff_plan，不随机漂移
- **日期漂移**：允许 `fetched_at` 用当前时间（新鲜感），但事件日期在剧本内

### 4.3 合规
- 公司名：随机字素组合（行业词表 × 地区词表 × 法人姓氏表），**上线前人工扫一遍**确认不与真实注册企业雷同（可用天眼查免费搜索抽查 10 家）
- USCC：占位规则（固定前缀 `MA3C`），**不做校验位**（避免"看起来真实但校验错误"的更糟局面）——报告里统一标注"演示数据"
- 冲突事件：坐标**偏移 ±0.5°**（不精确指向真实敏感设施），actor 名用"北方武装"式代称
- 全局水印：所有 mock 响应带 `data_banner: '演示数据 · 非真实企业信息'` 字段，前端报告页固定展示 banner

### 4.4 量级与体积预算
| 数据族 | 实体/条数 | 单条均值 | 小计 |
|---|---|---|---|
| dde | 30 家（A5/B5/C5/D2/E13 同名干扰）| 8KB | 240KB |
| ddr | C/D/E 档为主，约 180 条 | 2KB | 360KB |
| sec | 220 事件（12 国 × 18 月）| 3KB | 660KB |
| macro | 12 国 × 7 序列 × 24 月 | 0.3KB | 250KB |
| fleet | 80 条 | 1KB | 80KB |
| **合计** | | | **~1.6MB**（< 预算 20MB ✅）|

---

## 5 落位文件结构（实现时，文档不含代码）

```
server/worldmonitor/dd/
  v1/lookup-entity.ts          # 复用现有 sanctions 的查询骨架，路由到 adapter
  v1/adapters.ts               # ★ 新增：MockDDAdapter / TianguaDDAdapter（接口一致）
server/worldmonitor/conflict/
  v1/list-sec-events.ts        # 同上模式：adapter 切换
mock-data/
  seed.jsonl                   # 人工剧本（§4.1）
  gen/                         # 生成器产物（gitignore）
    dde.jsonl / ddr.jsonl / sec.jsonl / macro.jsonl / fleet.jsonl
docs/mock-coverage-matrix.md   # 验收矩阵：每个面板 × 每个数据族 × 演示档位
```

**不做的事**（明确边界，防范围蔓延）：
- ❌ 不 mock 地图瓦片（用真实 PMTiles）
- ❌ 不 mock Redis 链路（走真实 redis）
- ❌ 不做"mock 数据实时变化"（`MOCK_REGEN_EVERY_MS` 默认 0）
- ❌ 不采集任何真实企业数据填充（红线，§ 1 已声明）

---

## 6 演示脚本（Demo 动线，mock 数据要支撑的 5 幕）

| 幕 | 动线 | 需要的 mock | 验收 |
|---|---|---|---|
| 1 | 输入"××新材料科技（山东）"→ 出报告 | E 档同名干扰 2 家 + B 档正主 | 消歧面板 → 选正主 → 黄色风险报告 |
| 2 | 报告里点"担保圈" | C 档环式 graph | 图谱 3 层 + 红旗 |
| 3 | 切"交叉核验"标签 | 同实体 2 源差异 | 差异表高亮 1 major |
| 4 | 切产品 A：同一实体的海外供应商（D 档）"某港口运营" | D 档 + 制裁命中 + 该国 conflict 事件 | 制裁红卡 + 事件时间线 + 国别风险分 |
| 5 | 问 LLM（qwen3.8:27b）"该标的尽调结论" | 全部 | 报告引用具体 mock 字段（evidence_ref 可点开溯源） |

每幕对应 `docs/mock-coverage-matrix.md` 一行，Demo 前按矩阵过一遍 = 验收标准。

---

## 7 与真实商务接口切换时的契约

`adapters.ts` 接口定义（mock 实现与 tiangua 实现共同满足）：

```ts
interface DDAdapter {
  name: string;
  lookupEntity(id: string): Promise<DDEntity>;
  lookupRisks(id: string): Promise<DDRiskHit[]>;
  lookupLegal(id: string): Promise<DDRiskHit[]>;
  lookupGraph(id: string, depth?: 2|3): Promise<{nodes: DDEntity[], edges: Edge[]}>;
  xcheck(id: string): Promise<XCheck>;          // 单源时返回 {verdict:'single_source'}
  health(): Promise<{ok: boolean, quota_left?: number, latency_ms: number}>;
}
```

- **Mock 的 `health()` 要返回假配额**（`quota_left: 10000`），让"配额告警"UI 也能演示
- 切换 = `.env.local` 一行 `DD_DATA_SOURCE=tiangua` + 填 API key，**不动任何产品代码**
- 失败降级契约：真实源 5xx/超时 → 自动 fallback `mock` + banner 升级为 ⚠ 模式（真实数据部分照常展示，缺失的族标"源不可用"）

---

## 8 工作量与优先级（给排期用）

| 优先级 | 项 | 估时 |
|---|---|---|
| P0 | seed.jsonl（30 实体 + 差异剧本，人工撰写最重要） | 1.5 天 |
| P0 | adapters.ts 接口 + MockDD/Sec 双实现 | 1 天 |
| P0 | 入库脚本（复用现有写入函数）+ redis 灌入 | 0.5 天 |
| P1 | 前端 banner + evidence_ref 溯源弹窗 | 1 天 |
| P1 | coverage-matrix + 5 幕动线彩排 | 0.5 天 |
| P2 | 真实源 adapter 骨架（只留接口 + 错误处理，不实现） | 0.5 天 |

**合计 ~5 人天**（不含前端面板视觉，面板已有）。
