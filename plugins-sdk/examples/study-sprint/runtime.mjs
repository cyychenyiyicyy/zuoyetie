// Zero-dependency Node.js ESM runtime for community.study-sprint v2
const chunks = [];
for await (const chunk of process.stdin) chunks.push(chunk);
const req = JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}');
const { actionId, payload = {} } = req;

const settings = payload.settings || {};
const storage = payload.storage || {};
const focusMinutes = Number(settings.focusMinutes || 25);
const dailyGoal = Math.max(1, Number(settings.dailyGoal || 4));
const current = Number(storage.completedRounds || 0);

function send(res) {
  process.stdout.write(JSON.stringify(res) + '\n');
}

if (actionId === 'completeRound') {
  const next = current + 1;
  const totalMin = next * focusMinutes;
  const pct = Math.min(100, Math.round((next / dailyGoal) * 100));
  send({
    storagePatches: { completedRounds: next },
    notice: `已完成第 ${next} 轮冲刺（累计专注 ${totalMin} 分钟，达成目标 ${pct}%）`,
  });
} else if (actionId === 'resetRounds') {
  send({
    storagePatches: { completedRounds: 0, sprint_checklist: [] },
    notice: '已重置今日专注轮次与核对清单',
  });
} else if (actionId === 'buildReport') {
  const ratio = Math.min(1, current / dailyGoal);
  const totalMin = current * focusMinutes;
  send({
    modalTitle: `晚自习专注简报（${payload.activeDate || ''}）`,
    modalBody: {
      type: 'column',
      props: { gap: 12 },
      children: [
        {
          type: 'ringProgress',
          props: {
            value: ratio,
            label: `已完成 ${current} / ${dailyGoal} 轮`,
            hint: `累计专注 ${totalMin} 分钟 · 今日共有 ${payload.homeworkCount || 0} 项作业`,
          },
        },
        {
          type: 'kvList',
          props: {
            items: [
              { key: '所属班级', value: payload.context?.className || '本机教室' },
              { key: '单轮时长', value: `${focusMinutes} 分钟` },
              { key: '今日作业科目', value: `${payload.subjectCount || 0} 科` },
            ],
          },
        },
      ],
    },
  });
} else {
  send({ notice: `已执行自习冲刺动作：${actionId}` });
}
