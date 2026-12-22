import { createInterface } from 'node:readline';

const input = createInterface({ input: process.stdin, crlfDelay: Infinity });
const send = (message) => process.stdout.write(JSON.stringify(message) + '\n');

if (process.argv[2] === '--service' && process.argv[3] === 'clock') {
  let start = Date.now();
  let lastReminder = start;
  for await (const line of input) {
    const { event, seq, payload } = JSON.parse(line);
    if (event === 'stop') break;
    const now = Date.now();
    if (event === 'command' && payload.params.command === 'reset') {
      start = now;
      lastReminder = now;
    }
    const seconds = Math.floor((now - start) / 1000);
    const minutes = Math.max(1, Number(payload.settings.minutes) || 25);
    const due = now - lastReminder >= minutes * 60000;
    if (due) lastReminder = now;
    send({
      ack: seq,
      storagePatches: { elapsed: Math.floor(seconds / 60) + ' 分 ' + seconds % 60 + ' 秒' },
      ...(due && payload.settings.remind ? { notice: '休息一下，看看远处吧。' } : {}),
    });
  }
} else {
  // Ordinary buttons retain the existing one-request protocol.
  for await (const line of input) {
    const { actionId } = JSON.parse(line);
    send(actionId === 'preview' ? { notice: '休息一下，看看远处吧。' } : {});
  }
}
