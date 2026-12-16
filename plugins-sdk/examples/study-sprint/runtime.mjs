// Optional Node.js runtime bridge for the Study Sprint TypeScript plugin.
// Reads JSON PluginRuntimeRequest from stdin and writes PluginActionResult to stdout.
let raw = '';
process.stdin.setEncoding('utf8');
process.stdin.on('data', (chunk) => {
  raw += chunk;
});
process.stdin.on('end', () => {
  try {
    const req = JSON.parse(raw || '{}');
    const actionId = req.actionId || '';
    const settings = req.payload?.settings || {};
    const current = Number(settings.completedRounds || 0);

    if (actionId === 'completeRound') {
      const next = current + 1;
      process.stdout.write(
        JSON.stringify({
          notice: `太棒了！已完成第 ${next} 轮自习冲刺`,
          settingPatches: { completedRounds: next },
        }),
      );
      return;
    }

    if (actionId === 'resetRounds') {
      process.stdout.write(
        JSON.stringify({
          notice: '已重置今日冲刺轮次为 0',
          settingPatches: { completedRounds: 0 },
        }),
      );
      return;
    }

    process.stdout.write(JSON.stringify({ notice: `已收到动作: ${actionId}` }));
  } catch (err) {
    process.stdout.write(
      JSON.stringify({ notice: `插件脚本异常: ${err.message}`, isError: true }),
    );
  }
});
