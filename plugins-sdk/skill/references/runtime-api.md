# Zuoyetie Plugin v3.0 — Node.js Runtime API (`runtime.mjs`)

For persistent workers and serviceCommand, see [the service protocol](../../services.md). The following section covers one-shot actions.

When a plugin declares `"runtimeScript": "runtime.mjs"` AND `"runtime:node"` and `"network:fetch"` in `permissions`, Zuoyetie spawns `node <pluginDir>/runtime.mjs` whenever an action is triggered on desktop.

> **Central Control Security Gate**: When a classroom PC is enrolled in Central Control, pushed plugins run in **declarative-only mode by default**. Node.js `runtime.mjs` execution is only enabled if BOTH the effective Central Control policy sets `allowNodePlugins: true` AND the administrator explicitly approves Node runtime for that specific plugin in `/admin/`.

## Protocol
- **Transport**: Single JSON object written to `stdin`; single JSON object read from `stdout`.
- **Timeout**: **6 seconds** for ordinary actions, **8 seconds** by default for hooks (configurable from 500 to 15000 ms) (matching desktop host `invokeNodePluginRuntime`). Keep execution fast and deterministic.
- **Dependencies**: Zero external npm packages (only Node.js built-ins like `node:fs`, `node:crypto`, `fetch`).

## Input JSON (`stdin`)

```json
{
  "pluginId": "community.homework-stats",
  "actionId": "analyzeToday",
  "payload": {
    "params": {
      "customKey": "value",
      "form": {
        "inputName": "value from textInput / selectInput / sliderInput / switchInput"
      }
    },
    "activeDate": "2026-12-18",
    "settings": { "targetDailyMax": 8 },
    "storage": { "completedRounds": 3 },
    "homeworkCount": 6,
    "subjectCount": 3,
    "subjectNames": {
      "math": "数学",
      "chinese": "语文"
    },
    "homework": {
      "math": [
        {
          "id": "hw1",
          "book": "练习册",
          "detail": "P12-14",
          "due": "明早",
          "note": "",
          "ts": 1734500000000,
          "subjectName": "数学"
        }
      ]
    },
    "recentDays": {
      "2026-12-18": {
        "math": {
          "subjectName": "数学",
          "items": [{ "id": "hw1", "book": "练习册", "detail": "P12-14", "due": "明早", "note": "", "ts": 1734500000000 }]
        }
      }
    },
    "checkin": {
      "leaveSeats": [3],
      "registered": ["hw1"],
      "missing": { "hw1": [7, 12] },
      "seatCount": 48,
      "activeSeatCount": 47
    },
    "context": {
      "theme": "light",
      "scale": 1.0,
      "orgName": "示例中学",
      "className": "高一(3)班",
      "enrolled": true
    }
  }
}
```
Permission gating:
- `homework`, `recentDays` (up to 7 recent days), and `subjectNames` are ONLY included if `homework:read` is declared.
- `checkin` is ONLY included if `checkin:read` is declared.
- `storage` is ONLY included if `storage:kv` is declared.
- `context` is ONLY included if `theme:read` is declared.

## Output JSON (`stdout` — `PluginActionResult`)

The host checks each field against the granted permissions. For v3 hooks, UI changes, syncResult, homeworkMutations, checkinMutations and prefsPatches, see [PluginActionResult](../../sdk/index.ts). Ordinary actions can return the following fields.

```json
{
  "notice": "已刷新统计报告",
  "isError": false,
  "copyText": "可选：复制到剪贴板的文本",
  "openPageKey": "可选：跳转页面 <pluginId>::<pageId>",
  "modalTitle": "可选：弹窗标题",
  "modalBody": { "type": "column", "children": [] },
  "settingPatches": { "someSettingKey": "newValue" },
  "storagePatches": { "completedRounds": 4 },
  "navigateDate": "2026-12-19",
  "overridePageKey": "community.homework-stats::overview",
  "pageBodyOverride": { "type": "column", "children": [] }
}
```

## Minimal Zero-Dependency Template (`runtime.mjs`)

```js
const chunks = [];
for await (const chunk of process.stdin) chunks.push(chunk);
const req = JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}');
const { actionId, payload = {} } = req;

function send(res) {
  process.stdout.write(JSON.stringify(res) + '\n');
}

if (actionId === 'myAction') {
  const count = Number(payload.storage?.count || 0) + 1;
  send({
    notice: `已完成第 ${count} 次操作`,
    storagePatches: { count },
  });
} else {
  send({ notice: `已收到动作：${actionId}` });
}
```
