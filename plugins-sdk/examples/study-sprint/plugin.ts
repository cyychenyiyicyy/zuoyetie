import { definePlugin, ui } from '../../sdk/index';

export default definePlugin({
  id: 'community.study-sprint',
  name: '自习冲刺与专注计次',
  version: '1.0.0',
  author: 'Zuoyetie TypeScript SDK Example',
  description: '演示用 TypeScript 注册底栏胶囊切页、底栏按钮、统一风格 UI 与动态 Node 运行时。',
  icon: 'rocket',
  permissions: [
    'homework:read',
    'dock:page',
    'dock:button',
    'settings:register',
    'ui:notify',
    'runtime:node',
  ],
  runtimeScript: 'runtime.mjs',
  dockPages: [
    {
      id: 'sprint',
      label: '自习冲刺',
      icon: 'rocket',
      title: '晚自习专注冲刺台',
      subtitle: '结合今日作业量规划每节自习节奏',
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
            value: '{{settings.completedRounds}} 轮',
            hint: '点击下方按钮自动累加',
            tone: 'secondary',
          }),
          ui.statCard({
            icon: 'book',
            label: '今日待完成作业',
            value: '{{homework.totalCount}} 项',
            hint: '{{homework.subjectCount}} 个学科',
            tone: 'tertiary',
          }),
        ]),
        ui.section({ title: '快捷控制', icon: 'bolt' }, [
          ui.row([
            ui.button({
              label: '完成一轮冲刺 (+1)',
              icon: 'check',
              variant: 'filled',
              actionId: 'completeRound',
            }),
            ui.button({
              label: '重置今日轮次',
              icon: 'refresh',
              variant: 'outlined',
              actionId: 'resetRounds',
            }),
          ]),
        ]),
        ui.section({ title: '今日作业对照', icon: 'checklist' }, [
          ui.homeworkSummary(),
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
    {
      key: 'focusMinutes',
      type: 'slider',
      label: '单轮专注时长（分钟）',
      defaultValue: 25,
      min: 10,
      max: 60,
      step: 5,
    },
    {
      key: 'completedRounds',
      type: 'number',
      label: '已完成轮次',
      defaultValue: 0,
    },
  ],
});
