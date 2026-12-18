#!/usr/bin/env node
/**
 * Scaffolds a new Zuoyetie v2 plugin project cleanly with zero dependencies.
 * Usage:
 *   node plugins-sdk/scripts/create-plugin.mjs --id community.demo --name "班级小助手" --template checklist --out ./my-plugin
 */
import fs from 'node:fs';
import path from 'node:path';

function parseArgs(argv) {
  const out = { template: 'minimal', author: 'Community Developer' };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a.startsWith('--')) {
      const k = a.slice(2);
      const v = argv[i + 1] && !argv[i + 1].startsWith('--') ? argv[++i] : 'true';
      out[k] = v;
    } else if (!out.id) {
      out.id = a;
    }
  }
  return out;
}

const args = parseArgs(process.argv.slice(2));
if (args.help || !args.id) {
  console.log(`Usage:
  node plugins-sdk/scripts/create-plugin.mjs --id <plugin-id> --name "<插件名称>" [--template minimal|countdown|schedule|checklist|stats] [--author "<作者>"] [--out <dir>]`);
  process.exit(args.help ? 0 : 1);
}

const id = String(args.id).trim();
if (!/^[a-z0-9][a-z0-9._-]{2,64}$/.test(id)) {
  console.error(`Invalid plugin id "${id}". Expected lowercase letters, digits, ".", "_", "-" (3-65 chars).`);
  process.exit(1);
}

const name = args.name || id;
const author = args.author || 'Community Developer';
const template = args.template || 'minimal';
const outDir = path.resolve(args.out || `./${id.split('.').pop()}`);

const templates = {
  minimal: () => ({
    manifest: {
      schemaVersion: 2,
      id,
      name,
      version: '1.0.0',
      author,
      description: `${name} — 作业帖 v2 声明式插件`,
      icon: 'extension',
      permissions: ['homework:read', 'dock:page', 'settings:register', 'ui:notify', 'storage:kv'],
      dockPages: [
        {
          id: 'main',
          label: name.slice(0, 6),
          icon: 'extension',
          title: name,
          subtitle: '{{control.orgName}} · {{control.className}} · {{date.display}}',
          body: {
            type: 'column',
            props: { gap: 14 },
            children: [
              {
                type: 'statGrid',
                props: { columns: 3 },
                children: [
                  {
                    type: 'statCard',
                    props: {
                      icon: 'book',
                      label: '今日作业总数',
                      value: '{{homework.totalCount}} 项',
                      hint: '{{homework.subjectCount}} 个学科',
                      tone: 'primary',
                    },
                  },
                  {
                    type: 'statCard',
                    props: {
                      icon: 'star',
                      label: '记录次数',
                      value: '{{storage.count}} 次',
                      hint: '持久化保存在插件私有存储',
                      tone: 'secondary',
                    },
                  },
                  {
                    type: 'statCard',
                    props: {
                      icon: 'school',
                      label: '当前班级',
                      value: '{{control.className}}',
                      hint: '{{control.orgName}}',
                      tone: 'tertiary',
                    },
                  },
                ],
              },
              {
                type: 'section',
                props: { title: '快捷操作', icon: 'bolt' },
                children: [
                  {
                    type: 'row',
                    props: { gap: 10 },
                    children: [
                      {
                        type: 'button',
                        props: {
                          label: '计次 +1',
                          icon: 'add',
                          variant: 'filled',
                          actionId: 'incrementStorage',
                          actionParams: { key: 'count', delta: 1, notice: '已记录 +1' },
                        },
                      },
                      {
                        type: 'button',
                        props: {
                          label: '复制今日作业',
                          icon: 'copy',
                          variant: 'tonal',
                          actionId: 'copySummary',
                        },
                      },
                    ],
                  },
                ],
              },
              {
                type: 'section',
                props: { title: '今日作业一览', icon: 'checklist' },
                children: [{ type: 'homeworkSummary' }],
              },
            ],
          },
        },
      ],
      settings: [
        {
          key: 'welcomeNote',
          type: 'text',
          label: '欢迎语',
          defaultValue: '保持专注，高效完成今日学习任务',
        },
      ],
    },
    runtime: null,
  }),

  countdown: () => ({
    manifest: {
      schemaVersion: 2,
      id,
      name,
      version: '1.0.0',
      author,
      description: '重要考试与学期节点倒计时插件（带底栏实时胶囊）',
      icon: 'countdown',
      permissions: ['dock:page', 'dock:capsule', 'settings:register', 'ui:notify'],
      dockCapsules: [
        {
          id: 'exam-pill',
          icon: 'countdown',
          title: '{{settings.examName}}',
          subtitle: '目标日 {{settings.targetDate}}',
          tone: 'primary',
          actionId: 'openPage',
          actionParams: { pageKey: `${id}::countdown` },
        },
      ],
      dockPages: [
        {
          id: 'countdown',
          label: '倒计时',
          icon: 'countdown',
          title: '{{settings.examName}}倒计时',
          subtitle: '{{settings.motto}}',
          body: {
            type: 'column',
            props: { gap: 14 },
            children: [
              {
                type: 'countdown',
                props: {
                  title: '距离 {{settings.examName}} 还有',
                  subtitle: '目标日期：{{settings.targetDate}}',
                  targetDate: '{{settings.targetDate}}',
                  fallbackDays: 30,
                },
              },
              {
                type: 'notice',
                props: {
                  icon: 'sparkle',
                  title: '班级冲刺寄语',
                  body: '{{settings.motto}}',
                },
              },
            ],
          },
        },
      ],
      settings: [
        { key: 'examName', type: 'text', label: '目标节点名称', defaultValue: '期末考试' },
        { key: 'targetDate', type: 'text', label: '目标日期 (YYYY-MM-DD)', defaultValue: '2027-01-20' },
        { key: 'motto', type: 'multiline', label: '激励标语', defaultValue: '稳扎稳打，每天进步一点点。' },
      ],
    },
    runtime: null,
  }),

  checklist: () => ({
    manifest: {
      schemaVersion: 2,
      id,
      name,
      version: '1.0.0',
      author,
      description: '班级放学前与值日交互式核对清单',
      icon: 'checklist',
      permissions: ['dock:page', 'dock:button', 'storage:kv', 'settings:register', 'ui:notify'],
      dockPages: [
        {
          id: 'board',
          label: '值日核对',
          icon: 'checklist',
          title: name,
          subtitle: '{{date.display}} · 勾选后自动持久化保存',
          body: {
            type: 'column',
            props: { gap: 14 },
            children: [
              {
                type: 'section',
                props: { title: '放学前必检项', icon: 'done', badge: '{{date.key}}' },
                children: [
                  {
                    type: 'checkboxList',
                    props: {
                      storageKey: 'daily_checks',
                      items: [
                        { id: 'c1', label: '黑板擦净，讲台整理完毕', subtitle: '值日小组长核验' },
                        { id: 'c2', label: '作业本分类收齐至课代表处', subtitle: '核对未交名单' },
                        { id: 'c3', label: '门窗、空调与一体机电源关闭', subtitle: '安全委员核验' },
                      ],
                    },
                  },
                  {
                    type: 'row',
                    props: { gap: 10 },
                    children: [
                      {
                        type: 'button',
                        props: {
                          label: '重置勾选状态',
                          icon: 'refresh',
                          variant: 'outlined',
                          actionId: 'resetStorage',
                        },
                      },
                    ],
                  },
                ],
              },
            ],
          },
        },
      ],
      dockButtons: [
        {
          id: 'quick-check',
          label: '放学核对',
          icon: 'checklist',
          actionId: 'openPage',
          actionParams: { pageKey: `${id}::board` },
        },
      ],
      settings: [],
    },
    runtime: null,
  }),

  schedule: () => ({
    manifest: {
      schemaVersion: 2,
      id,
      name,
      version: '1.0.0',
      author,
      description: '班级作息时间轴与课程表插件',
      icon: 'schedule',
      permissions: ['dock:page', 'settings:register'],
      dockPages: [
        {
          id: 'schedule',
          label: '课程表',
          icon: 'schedule',
          title: name,
          subtitle: '{{control.className}} · {{date.display}}',
          body: {
            type: 'column',
            props: { gap: 14 },
            children: [
              {
                type: 'section',
                props: { title: '今日作息时间轴', icon: 'timeline' },
                children: [
                  {
                    type: 'timeline',
                    props: {
                      items: [
                        { time: '07:40', title: '早读', subtitle: '语文/英语交替领读', status: 'done' },
                        { time: '08:20', title: '上午课程', subtitle: '1-4 节正课', status: 'active' },
                        { time: '14:00', title: '下午课程', subtitle: '5-7 节正课 + 社团', status: 'upcoming' },
                        { time: '17:30', title: '晚间自习', subtitle: '对照作业帖逐项完成', status: 'upcoming' },
                      ],
                    },
                  },
                ],
              },
            ],
          },
        },
      ],
      settings: [],
    },
    runtime: null,
  }),

  stats: () => ({
    manifest: {
      schemaVersion: 2,
      id,
      name,
      version: '1.0.0',
      author,
      description: '结合 Node 运行时分析每日作业分布与提交率',
      icon: 'analytics',
      permissions: ['homework:read', 'checkin:read', 'dock:page', 'ui:notify', 'runtime:node'],
      runtimeScript: 'runtime.mjs',
      dockPages: [
        {
          id: 'stats',
          label: '统计分析',
          icon: 'analytics',
          title: name,
          subtitle: '{{date.display}} · 实时统计',
          body: {
            type: 'column',
            props: { gap: 14 },
            children: [
              { type: 'checkinSummary' },
              {
                type: 'button',
                props: {
                  label: '计算各科作业分布',
                  icon: 'barChart',
                  variant: 'filled',
                  actionId: 'analyzeToday',
                },
              },
            ],
          },
        },
      ],
      settings: [],
    },
    runtime: `// Zero-dependency Node ESM runtime for ${id}
const chunks = [];
for await (const chunk of process.stdin) chunks.push(chunk);
const req = JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}');
const { actionId, payload = {} } = req;

if (actionId === 'analyzeToday') {
  const hw = payload.homework || {};
  const bars = Object.entries(hw)
    .filter(([, items]) => Array.isArray(items) && items.length > 0)
    .map(([sub, items]) => ({ label: sub, value: items.length, display: items.length + ' 项' }));
  process.stdout.write(JSON.stringify({
    notice: '已更新当日各科作业分布图表',
    modalTitle: '今日各科作业量分布',
    modalBody: bars.length
      ? { type: 'barChart', props: { items: bars } }
      : { type: 'emptyState', props: { icon: 'book', title: '今日暂无作业', subtitle: '布置作业后再查看分布' } },
  }) + '\\n');
} else {
  process.stdout.write(JSON.stringify({ notice: '已执行动作：' + actionId }) + '\\n');
}
`,
  }),
};

const factory = templates[template];
if (!factory) {
  console.error(`Unknown template "${template}". Available: ${Object.keys(templates).join(', ')}`);
  process.exit(1);
}

const { manifest, runtime } = factory();
fs.mkdirSync(outDir, { recursive: true });
fs.writeFileSync(path.join(outDir, 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n', 'utf8');
if (runtime) {
  fs.writeFileSync(path.join(outDir, 'runtime.mjs'), runtime, 'utf8');
}
fs.writeFileSync(
  path.join(outDir, 'README.md'),
  `# ${name}\n\n- Plugin ID: \`${id}\`\n- Template: \`${template}\`\n\n## Validate & Pack\n\n\`\`\`bash\nnode plugins-sdk/scripts/validate-plugin.mjs "${outDir}" --smoke\nnode plugins-sdk/scripts/pack-plugin.mjs "${outDir}"\n\`\`\`\n`,
  'utf8',
);

console.log(`Created Zuoyetie v2 plugin "${name}" (${id}) at ${outDir}`);
