#!/usr/bin/env node
/**
 * Strictly validates one or more Zuoyetie v2 plugin directories.
 * Usage:
 *   node plugins-sdk/scripts/validate-plugin.mjs <plugin-dir> [more-dirs...] [--smoke]
 */
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { validateManifest, readZipBuffer } from '../sdk/index.mjs';

const rawArgs = process.argv.slice(2);
const smoke = rawArgs.includes('--smoke');
const targets = rawArgs.filter((a) => !a.startsWith('--'));

if (targets.length === 0) {
  console.error('Usage: node plugins-sdk/scripts/validate-plugin.mjs <plugin-dir> [...] [--smoke]');
  process.exit(1);
}

let failures = 0;

for (const target of targets) {
  const resolved = path.resolve(target);
  let dir = resolved;
  let tempExtract = '';
  if (fs.existsSync(resolved) && fs.statSync(resolved).isFile() && /\.(ztp|zytplugin|zip)$/i.test(resolved)) {
    tempExtract = fs.mkdtempSync(path.join(os.tmpdir(), 'zyt-ztp-val-'));
    try {
      if (fs.statSync(resolved).size > 32 * 1024 * 1024) throw new Error('Archive is too large');
      const entries = readZipBuffer(fs.readFileSync(resolved));
      for (const [rel, data] of Object.entries(entries)) {
        const out = path.join(tempExtract, rel);
        fs.mkdirSync(path.dirname(out), { recursive: true });
        fs.writeFileSync(out, data);
      }
      dir = tempExtract;
    } catch (err) {
      console.error(`  FAIL  Invalid .ztp archive ${resolved}: ${err.message}`);
      fs.rmSync(tempExtract, { recursive: true, force: true });
      failures++;
      continue;
    }
  }
  try {
  const manifestPath = path.join(dir, 'manifest.json');
  console.log(`\nValidating ${resolved} ...`);
  if (!fs.existsSync(manifestPath)) {
    console.error(`  FAIL  Missing manifest.json`);
    failures++;
    continue;
  }

  let manifest;
  try {
    manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
  } catch (err) {
    console.error(`  FAIL  Invalid JSON: ${err.message}`);
    failures++;
    continue;
  }

  const res = validateManifest(manifest);
  for (const w of res.warnings) {
    console.warn(`  WARN  ${w}`);
  }
  for (const e of res.errors) {
    console.error(`  FAIL  ${e}`);
  }

  let runtimeOk = true;
  if (manifest.runtimeScript) {
    const runtimeFull = path.resolve(dir, manifest.runtimeScript);
    const rel = path.relative(dir, runtimeFull);
    if (rel.startsWith('..') || path.isAbsolute(rel)) {
      console.error(`  FAIL  runtimeScript escapes plugin directory: ${manifest.runtimeScript}`);
      runtimeOk = false;
    } else if (!fs.existsSync(runtimeFull)) {
      console.error(`  FAIL  Missing declared runtimeScript: ${manifest.runtimeScript}`);
      runtimeOk = false;
    } else {
      const syntax = spawnSync(process.execPath, ['--check', runtimeFull], { encoding: 'utf8' });
      if (syntax.status !== 0) {
        console.error(`  FAIL  runtimeScript syntax check failed:\n${syntax.stderr}`);
        runtimeOk = false;
      } else if (smoke) {
        const sampleReq = JSON.stringify({
          pluginId: manifest.id,
          actionId: '__smoke__',
          payload: {
            params: {},
            activeDate: '2026-12-18',
            settings: Object.fromEntries((manifest.settings || []).map((s) => [s.key, s.defaultValue])),
            storage: {},
            homeworkCount: 3,
            subjectCount: 2,
            subjectNames: { math: '数学', chinese: '语文' },
            homework: {
              math: [{ id: '1', book: '练习册', detail: 'P12-14', due: '明早', note: '', ts: 1, subjectName: '数学' }],
              chinese: [{ id: '2', book: '背诵', detail: '古诗两首', due: '', note: '', ts: 2, subjectName: '语文' }],
            },
            recentDays: {
              '2026-12-18': {
                math: { subjectName: '数学', items: [{ id: '1', book: '练习册', detail: 'P12-14', due: '明早', note: '', ts: 1 }] },
                chinese: { subjectName: '语文', items: [{ id: '2', book: '背诵', detail: '古诗两首', due: '', note: '', ts: 2 }] },
              },
            },
            checkin: { leaveSeats: [3], registered: ['1'], missing: { '1': [7, 12] }, seatCount: 48, activeSeatCount: 48 },
            context: { theme: 'light', scale: 1, orgName: '测试中学', className: '高一1班', enrolled: true },
          },
        });
        const run = spawnSync(process.execPath, [runtimeFull], {
          input: sampleReq, // Keep the one-shot action contract.
          encoding: 'utf8',
          timeout: 5000,
        });
        if (res.ok) for (const service of manifest.backgroundServices ?? []) {
          const { payload } = JSON.parse(sampleReq);
          const requests = ['start', 'settings', 'context', 'tick'].map((event, i) =>
            JSON.stringify({ event, seq: i + 1, payload }));
          const worker = spawnSync(process.execPath, [runtimeFull, '--service', service.id], {
            input: [...requests, '{"event":"stop"}', ''].join('\n'), encoding: 'utf8', timeout: 6000,
          });
          try {
            if (worker.status !== 0) throw new Error(worker.error?.message || worker.stderr || 'worker failed');
            const replies = worker.stdout.trim().split('\n').map(line => JSON.parse(line));
            const acks = replies.filter(m => m.ack !== undefined).map(m => m.ack);
            if (JSON.stringify(acks) !== '[1,2,3,4]') throw new Error('expected acknowledgements 1–4');
            console.log('  PASS  service lifecycle: ' + service.id);
          } catch (err) {
            console.error('  FAIL  service ' + service.id + ': ' + err.message);
            runtimeOk = false;
          }
        }
        if (run.status !== 0) {
          console.error(`  FAIL  runtimeScript smoke run exited ${run.status}: ${run.stderr}`);
          runtimeOk = false;
        } else {
          try {
            const parsed = JSON.parse((run.stdout || '').trim());
            if (typeof parsed !== 'object' || parsed === null) throw new Error('Output must be JSON object');
            console.log(`  PASS  runtimeScript smoke test returned valid JSON`);
          } catch (err) {
            console.error(`  FAIL  runtimeScript stdout is not valid JSON: ${err.message} (got: ${run.stdout})`);
            runtimeOk = false;
          }
        }
      }
    }
  }

  if (res.ok && runtimeOk) {
    console.log(`  PASS  ${manifest.id} v${manifest.version} (${manifest.permissions?.length || 0} permissions)`);
  } else {
    failures++;
  }
  } finally {
    if (tempExtract && fs.existsSync(tempExtract)) {
      fs.rmSync(tempExtract, { recursive: true, force: true });
    }
  }
}

process.exit(failures > 0 ? 1 : 0);
