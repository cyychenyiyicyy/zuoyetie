# 插件设置页与后台服务

可直接运行的例子见 [自习时钟](examples/study-clock/manifest.json) 和 [计时脚本](examples/study-clock/runtime.mjs)。它在设置侧栏新增一页，每隔 15 秒刷新底栏，允许从页面重置计时。计时从当前服务启动时开始，重新启动后重新计时。

## 试用

1. 在 Windows 或 Linux 桌面端打开「设置 → 插件扩展 → 导入插件」，选择示例目录的 `manifest.json`，启用插件。设置侧栏会出现「自习时钟」。
2. 在插件管理卡上允许当前版本运行 Node，再打开「允许常驻后台服务」。需要系统 PATH 中有 Node.js。请先检查脚本来源和内容，Node 进程能直接访问本机文件和网络，宿主权限仅约束作业帖提供的数据和功能。
3. 查看计时服务状态，切换到「自习时钟」调整间隔。关闭设置窗口仍能在底栏看到时长变化。点「重新计时」可向同一个服务实例发出命令。
4. 关闭授权或停用插件后计时停止。服务崩溃、消息错误或响应超时后，在插件管理卡点「重试」。退到托盘仍运行，真正退出应用时停止。没有安装系统服务。

## 在设置侧栏加页面

声明 `settings:register` 权限即可使用 `settingsPages`，纯 JSON 插件也可用。每个插件最多 12 页。页面 ID 在该插件内唯一，使用字母或数字开头，后面可用字母、数字、点、下划线和短横线，总长 1 至 64。页面标题、图标、说明和正文独立于底栏页面。设置锁同样保护插件页面。

```json
{
  "schemaVersion": 2,
  "id": "example.study",
  "name": "自习计划",
  "version": "1.0.0",
  "author": "班委",
  "permissions": ["settings:register"],
  "settings": [
    {"key":"goal","type":"text","label":"今日目标","defaultValue":"完成错题整理"}
  ],
  "settingsPages": [{
    "id": "plan",
    "label": "自习计划",
    "title": "本班自习计划",
    "icon": "book",
    "body": {"type":"text","props":{"text":"当前目标  {{settings.goal}}"}},
    "settingKeys": ["goal"]
  }]
}
```

`body` 使用[原生组件](skill/references/components.md)。`settingKeys` 从清单选出要在正文下显示的设置项，按 `settings` 声明顺序排列，值与管理卡共享、自动保存。可创建多页，分别放不同的表单。页面停用后自动从侧栏移除。

## 注册常驻服务

每个插件最多 4 个服务，ID 规则同页面。需要 `runtimeScript` 和 `runtime:node`、`network:fetch`、`timer:schedule` 三项权限。没有服务声明的旧插件继续使用原协议。集控下需要有明确的托管分配、全局 Node 开关、管理员逐插件放行、版本和权限匹配以及文件校验通过。

```json
{
  "runtimeScript": "runtime.mjs",
  "backgroundServices": [
    {"id":"clock", "label":"自习计时服务", "intervalSec":15}
  ]
}
```

每个服务运行一个 `node runtime.mjs --service <id>` 子进程。进程用 UTF-8 逐行收发 JSON，日志请写 stderr。普通按钮仍会调用无参数脚本，按[单次请求协议](skill/references/runtime-api.md)工作。脚本应以启动参数区分这两种模式。

| 宿主事件 | 发送时机 |
| --- | --- |
| `start` | 载入本地数据且授权满足后，首次发送完整快照 |
| `settings` | 用户修改插件自己的设置 |
| `context` | 日期变化，或插件有权读取的作业、登记、科目、主题变化 |
| `tick` | 按 `intervalSec` 每 5 至 86400 秒一次，省略或填 0 可只响应事件 |
| `command` | 按钮用 `serviceCommand` 调用本插件的运行中服务 |
| `stop` | 释放计时器、关闭资源、退出进程。请同时处理 stdin EOF |

请求示例与响应示例分别为

```json
{"seq":1,"event":"start","payload":{"activeDate":"2026-12-25","params":{},"settings":{"minutes":25},"storage":{},"homeworkCount":0,"subjectCount":0}}
```

```json
{"ack":1,"storagePatches":{"elapsed":"0 分 0 秒"}}
```

除 `stop` 外，每次须在 5 秒内返回一条含相同 `ack` 的消息。宿主串行发送，忙时合并自动刷新事件，下次携带最新快照。停止时留出 1 秒清理。消息单行最多 64 KiB，每秒最多 10 次更新。服务可在空闲时主动发送不含 `ack` 的更新。

- `payload` 按单次请求的数据权限生成。没有读取权限时不发送对应的业务明细。宿主授权字段不进入插件设置快照。
- `storagePatches` 需要 `storage:kv`，每个键写入本插件存储，值为 null 时删除。页面和底栏可直接绑定 `{{storage.elapsed}}`。
- `notice` 需要 `ui:notify`，最多 300 个字符，同一服务每 10 秒最多一次。后台消息不能打开页面、改写作业或操作剪贴板。

下面的按钮把参数发给本插件的计时进程。服务通过 `payload.params.command` 读取命令，表单数据在 `payload.params.form`。忙碌或未启动时会提示用户。

```json
{"type":"button","props":{"label":"重新计时","actionId":"serviceCommand","actionParams":{"serviceId":"clock","command":"reset"}}}
```

## 校验与打包

在仓库根目录执行以下命令。冒烟测试会实际执行插件代码，只使用可信目录。

```sh
node plugins-sdk/scripts/validate-plugin.mjs plugins-sdk/examples/study-clock --smoke
node plugins-sdk/scripts/pack-plugin.mjs plugins-sdk/examples/study-clock
flutter test --no-pub test/plugin_services_test.dart
```

将环境变量 `TEST_PLUGIN_NODE` 设为 `1` 会额外测试 Flutter 与真实 Node 进程的多次通信。
