# tools/ — WorldMonitor Demo 工具与文档

| 文件 | 说明 |
|---|---|
| `offline-dataloader.html` | **离线数据采集工具**（单文件，浏览器打开即用）。在有网机器上采集 GDELT / FRED / ACLED / RSS 数据，打包成 `worldmonitor-offline-pack.json` 后上传服务器导入。CORS 受限的源自动生成 curl 兜底命令 |
| `NEWS-RSS-TELEGRAM-CONFIG.md` | **新闻 / RSS / Telegram 完整配置文档**：relay 出站代理、内置 488 feed 现状、Telegram 两套体系（MTProto OSINT 面板 vs Bot API 通知）、ACLED 离线导入流程、验收清单、环境变量速查 |
| `MOCK-DATA-DESIGN.md` | **Mock 数据设计**（架构 + schema + 生成规则 + 合规红线 + 5 幕演示动线，**不写代码**）：背调 5 档公司池、交叉核验差异表、统一 DTO、与真实商务接口的适配器契约 |

## 30 秒上手（离线工具）

1. 把 `offline-dataloader.html` 拷到**能上网的机器**，双击用浏览器打开
2. 各卡片按需填参数（FRED Key、ACLED 账号、日期区间），点各卡片的「生成/采集」
3. 被 CORS 拦的源会显示"✗"并自动生成 curl 命令（右侧蓝框）——在联网机器终端跑一遍即可
4. 点底部 **「📦 合并全部 → worldmonitor-offline-pack.json」**，把导出的 json 交给服务器
5. 服务器侧：`scp worldmonitor-offline-pack.json user@server:/data/projects/worldmonitor/imports/`，然后运行导入脚本（待 Phase B 落地，见 CONFIG 文档 §5.4）

## 状态标记（2026-09-23 实测）

- GDELT lastupdate / export：CORS 开放 ✅ 浏览器可直拉（官方限流 1 请求/5s，工具已内置间隔）
- FRED observations API：需 Key；浏览器直下可能被风控拦 → 工具默认给 curl
- ACLED OAuth+read：需账号；本机 DNS 不通 → 必须离线采集
- RSS feed：取决于服务器出网，走 relay 代理（见 CONFIG 文档 §2）
- Telegram：`api.telegram.org` 出口待验证（CONFIG 文档 §4）
