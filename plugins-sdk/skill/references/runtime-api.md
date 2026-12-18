# Zuoyetie Plugin v2 — Node.js Runtime API (`runtime.mjs`)

When a plugin declares `"runtimeScript": "runtime.mjs"` AND `"runtime:node"` in `permissions`, Zuoyetie spawns `node <pluginDir>/runtime.mjs` whenever an action is triggered on desktop.

## Protocol
- **Transport**: Single JSON object written to `stdin`; single JSON object read from `stdout`.
- **Timeout**: 8 seconds hard timeout. Keep execution fast and deterministic.
- **Dependencies**: Zero external npm packages (only Node.js built-ins like `node:fs`, `node:crypto`, `fetch`). This guarantees plugins work seamlessly when pushed remotely via Central Control!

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
    "homework": {
      "math": [{ "id": "hw1", "book": "练习册", "detail": "P12-14", "due": "明早", "note": "", "ts": 1734500000000 }]
    },
    "checkin": {
      "leaveSeats": [3],
      "registeredItems": ["math:hw1"],
      "missingByItem": { "math:hw1": [7, 12] }
    },
    "context": {
      "theme": "light",
      "scale": 1.0,
      "orgName": "示范实验中学",
      "className": "高一(3)班",
      "enrolled": true
    }
  }
}
```
Note: `homework` is only included if `homework:read` is declared; `checkin` only if `checkin:read` is declared; `context` only if `theme:read` is declared.

## Output JSON (`stdout` — `PluginActionResult`)

Return any combination of fields:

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
  "addHomework": {
    "subject": "math",
    "book": "口算打卡",
    "detail": "第 15 页",
    "due": "今晚"
  },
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
