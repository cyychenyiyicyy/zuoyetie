import { definePlugin, ui } from '../../sdk/index.ts';

/**
 * TypeScript authoring source for community.study-sprint v2.
 * Mirrors manifest.json with full IDE type safety across permissions, icons & MD3 UI DSL.
 */
export default definePlugin({
  id: 'community.study-sprint',
  name: '自习冲刺与专注计次',
  version: '2.0.0',
  author: 'Zuoyetie Plugin SDK v2',
  description: '展示 v2 选项卡、交互式核对清单、实时倒计时、私有存储与 Node 运行时联动。',
  icon: 'rocket',
  tags: ['自习', '专注', '打卡'],
  permissions: [
    'homework:read',
    'dock:page',
    'dock:button',
    'dock:capsule',
    'settings:register',
    'ui:notify',
    'ui:modal',
    'storage:kv',
    'theme:read',
    'runtime:node',
  ],
  runtimeScript: 'runtime.mjs',
  dockCapsules: [
    {
      id: 'sprint-pill',
      icon: 'rocket',
      title: '自习 {{storage.completedRounds}} 轮',
      subtitle: '每轮 {{settings.focusMinutes}} 分',
      tone: 'secondary',
      actionId: 'openPage',
      actionParams: { pageKey: 'community.study-sprint::sprint' },
    },
  ],
  dockPages: [
    {
      id: 'sprint',
      label: '自习冲刺',
      icon: 'rocket',
      title: '晚自习专注冲刺台',
      subtitle: '{{control.orgName}} · {{control.className}} · {{date.display}}',
      body: ui.column([
        ui.statGrid([
          ui.statCard({
            icon: 'timer',
            label: '单轮专注时长',
            value: '{{settings.focusMinutes}} 分钟',
            hint: '建议每轮专注后休息 5 分钟',
            tone: 'primary',
          }),
          ui.statCard({
            icon: 'check',
            label: '已完成冲刺轮次',
            value: '{{storage.completedRounds}} / {{settings.dailyGoal}} 轮',
            hint: '进度自动保存在插件私有存储',
            tone: 'secondary',
          }),
          ui.statCard({
            icon: 'book',
            label: '今日待完成作业',
            value: '{{homework.totalCount}} 项',
            hint: '{{homework.subjectCount}} 个学科',
            tone: 'tertiary',
          }),
        ], 3),
        ui.tabs([
          {
            label: '冲刺控制',
            icon: 'bolt',
            body: ui.column([
              ui.section({ title: '快捷控制与目标进度', icon: 'rocket', badge: '{{settings.sprintPhase}}' }, [
                ui.row([
                  ui.button({ label: '完成一轮冲刺 (+1)', icon: 'check', variant: 'filled', actionId: 'completeRound' }),
                  ui.button({ label: '生成今晚学习简报', icon: 'analytics', variant: 'tonal', actionId: 'buildReport' }),
                  ui.button({ label: '重置今日轮次', icon: 'refresh', variant: 'outlined', actionId: 'resetRounds' }),
                ]),
              ]),
              ui.section({ title: '晚自习节奏检查项', icon: 'checklist' }, [
                ui.checkboxList({
                  storageKey: 'sprint_checklist',
                  items: [
                    { id: 'desk', label: '桌面清理完成，只留本节作业资料', subtitle: '开场前 2 分钟' },
                    { id: 'hard', label: '优先攻克数学/理科重点作业', subtitle: '精力最集中阶段' },
                    { id: 'recite', label: '整理错题与明早背诵任务', subtitle: '收尾前 15 分钟' },
                  ],
                }),
              ]),
            ], 12),
          },
          {
            label: '今日作业对照',
            icon: 'book',
            body: ui.section({ title: '今日作业清单', badge: '{{homework.totalCount}} 项' }, [
              ui.homeworkSummary(),
            ]),
          },
        ]),
      ]),
    },
  ],
  dockButtons: [
    {
      id: 'sprint-plus',
      label: '冲刺+1',
      icon: 'rocket',
      tooltip: '记录完成一轮晚自习专注冲刺',
      actionId: 'completeRound',
    },
  ],
  settings: [
    { key: 'focusMinutes', type: 'slider', label: '单轮专注时长（分钟）', defaultValue: 25, min: 10, max: 60, step: 5 },
    { key: 'dailyGoal', type: 'number', label: '每日目标冲刺轮次', defaultValue: 4 },
    {
      key: 'sprintPhase',
      type: 'select',
      label: '自习时段',
      defaultValue: '晚自习',
      options: [
        { value: '午间自习', label: '午间自习' },
        { value: '晚自习', label: '晚自习' },
        { value: '考前冲刺', label: '考前冲刺' },
      ],
    },
  ],
});
