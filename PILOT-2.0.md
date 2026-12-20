# 作业帖 2.0 试点与发版核验记录

2026-12-20 · `main` · 桌面 / 服务端 / 安卓三仓同步核验。服务端与安卓为独立子仓，提交与发布时先完成两子仓变更，再更新桌面仓子模块指针。

## 自动化验证汇总

| 项目 | 结果与覆盖范围 |
| --- | --- |
| 桌面端（Linux & Windows CI） | `verify_project.cjs` 全绿、`dart analyze` 0 问题、`flutter test` 78+ 项全通过、Debian 10（GLIBC <= 2.28）真编译 + `.deb` 跨发行版冒烟通过、Windows x64 真编译 + `test-install.ps1` + `handoff-test.cjs` 全通过；CI 新增 `UPDATE_SIGNING_KEY` 与内置 `k2` 公钥往返签名/验签闸门。 |
| 安卓端（Android CI） | `dart analyze` 0 问题、`flutter test` 全通过、带证书指纹校验的签名 APK 真编译通过；`versionCode`（`2.0.0+20`）严格高于历史已发布版本及全部历史 CI 构建号（`<= 11`），发布工作流强制校验单调递增。 |
| 服务端（Server CI） | Node 24 全部 8 组回归测试全通过（含真实旧库升级、坏备份回滚不破坏原库与原私钥、入网空标识拒绝、`PUBLIC_READ` 覆盖保护、AI 开关与并发配额、只读拦截、策略 JSON 校验、命令归属与过期边界）；Docker Compose 真实构建与 Edge/Chromium Web E2E 全通过。 |
| 三端联调与更新助手 | `tool/companion_test.dart.in` 桌面+服务端+安卓双向同步通过；`installer/handoff-test.cjs` 验证 Windows/Linux 一行安装、中断重装恢复、坏包拒装、启动失败自动回滚、回滚后抑制重试与离线回退上一版。 |
| 许可与素材审计 | 40 张来源不明历史 WebP 已从仓库彻底移除；全部主题与圣诞作业树均纯代码绘制；开屏底部署名头像使用离线静态 `author_avatar.png`；第三方依赖清单见 `THIRD-PARTY-NOTICES.md`。 |

## 现场试点重点核查项

1. **统信 UOS 20 普通用户**：首次从 v1.9 升级须人工安装一次（`sudo apt install` 或普通用户运行一行脚本 `install.sh`）；确认安装、入网、免密静默更新、回滚与小窗四边拖拽、软件渲染下圣诞主题 CPU 表现。
2. **双屏与时钟校准**：在显示器 + 希沃双屏教室机验证副屏最大化不被误搬回主屏；试点前确认教室机与服务器系统时钟/NTP 偏差在 10 分钟以内（超偏会在后台设备状态与拒绝详情中明确提示）。
3. **Windows 标准用户**：验证一行安装 / Setup 安装、ZIP 静默更新、回滚与卸载清理自启项。
4. **Android 真机与手机网页**：验证局域网 HTTP 连接集控、v1.1.0 覆盖安装、浅/深色科目色、离线快照重启与手机网页 SSE 长时间稳定运行。
5. **Docker 端口与备份迁移**：按 `companions/server/README.md` 验证 `.env` 改宿主机 `PORT` 与 `.zytbak.gz` 全量备份恢复（注意迁移新机需同步备份 `server-secret.key` 以保留已加密的 AI 上游密钥）。
