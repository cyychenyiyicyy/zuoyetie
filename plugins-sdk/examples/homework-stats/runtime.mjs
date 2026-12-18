// Zero-dependency Node.js ESM runtime for community.homework-stats v2
const SUBJECT_NAMES = {
  chinese: '语文',
  math: '数学',
  english: '英语',
  physics: '物理',
  chemistry: '化学',
  biology: '生物',
  history: '历史',
  geography: '地理',
  politics: '道法/政治',
  other: '其他',
};

const chunks = [];
for await (const chunk of process.stdin) chunks.push(chunk);
const req = JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}');
const { actionId, payload = {} } = req;

const homework = payload.homework || {};
const checkin = payload.checkin || { leaveSeats: [], registeredItems: [], missingByItem: {} };
const maxItems = Number(payload.settings?.maxRecommendedItems || 10);

const bars = Object.entries(homework)
  .filter(([, items]) => Array.isArray(items) && items.length > 0)
  .sort((a, b) => b[1].length - a[1].length)
  .map(([sub, items]) => ({
    label: SUBJECT_NAMES[sub] || sub,
    value: items.length,
    display: `${items.length} 项`,
  }));

const totalItems = bars.reduce((acc, b) => acc + b.value, 0);
const missingTotal = Object.values(checkin.missingByItem || {}).reduce(
  (acc, arr) => acc + (Array.isArray(arr) ? arr.length : 0),
  0,
);
const loadRatio = Math.min(1, totalItems / Math.max(1, maxItems));

function send(res) {
  process.stdout.write(JSON.stringify(res) + '\n');
}

if (actionId === 'copyStatsBrief') {
  const lines = [
    `【${payload.context?.className || '班级'} 作业统计 · ${payload.activeDate || ''}】`,
    `今日共布置 ${totalItems} 项作业（涉及 ${bars.length} 科）：`,
    ...bars.map((b) => `- ${b.label}：${b.display}`),
    `登记请假：${(checkin.leaveSeats || []).length} 人，未交累计：${missingTotal} 人次`,
  ];
  send({
    copyText: lines.join('\n'),
    notice: '已复制当日作业负荷统计简报到剪贴板',
  });
} else {
  const overloaded = totalItems > maxItems;
  send({
    notice: `分析完成：共 ${totalItems} 项作业`,
    modalTitle: `今日各科作业负荷分布（${payload.activeDate || ''}）`,
    modalBody: {
      type: 'column',
      props: { gap: 14 },
      children: [
        {
          type: 'ringProgress',
          props: {
            value: loadRatio,
            label: overloaded ? '今日作业量偏高，建议适度减负' : '今日作业负荷处于合理区间',
            hint: `共 ${totalItems} 项 / 建议上限 ${maxItems} 项 · 未交累计 ${missingTotal} 人次`,
          },
        },
        bars.length > 0
          ? { type: 'barChart', props: { items: bars } }
          : {
              type: 'emptyState',
              props: {
                icon: 'book',
                title: '当日暂未布置作业',
                subtitle: '添加作业后即可查看各科分布柱状图',
              },
            },
      ],
    },
  });
}
