#!/usr/bin/env node
/**
 * Validates and packs a Zuoyetie v2 plugin into:
 *   1. dist/manifest.json (+ runtimeScript) — for local desktop import
 *   2. dist/<id>-<version>.ztplugin.json — single-file bundle with SHA-256 for Central Control Admin Console upload
 *
 * Usage:
 *   node plugins-sdk/scripts/pack-plugin.mjs <plugin-dir> [--out <output-dir>]
 */
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { validateManifest } from '../sdk/index.mjs';

const args = process.argv.slice(2);
const outIdx = args.indexOf('--out');
const customOut = outIdx >= 0 ? args[outIdx + 1] : null;
const targetArg = args.find((a, i) => !a.startsWith('--') && (outIdx < 0 || i !== outIdx + 1));

if (!targetArg) {
  console.error('Usage: node plugins-sdk/scripts/pack-plugin.mjs <plugin-dir> [--out <dir>]');
  process.exit(1);
}

const srcDir = path.resolve(targetArg);
const manifestPath = path.join(srcDir, 'manifest.json');
if (!fs.existsSync(manifestPath)) {
  console.error(`Missing manifest.json in ${srcDir}`);
  process.exit(1);
}

const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
const check = validateManifest(manifest);
for (const w of check.warnings) console.warn(`WARN: ${w}`);
if (!check.ok) {
  for (const e of check.errors) console.error(`ERROR: ${e}`);
  process.exit(1);
}

const outDir = customOut ? path.resolve(customOut) : path.join(srcDir, 'dist');
fs.mkdirSync(outDir, { recursive: true });
const manifestText = JSON.stringify(manifest, null, 2) + '\n';
fs.writeFileSync(path.join(outDir, 'manifest.json'), manifestText, 'utf8');

let runtimeSource = '';
let runtimeRel = '';
if (manifest.runtimeScript) {
  const runtimeSrc = path.resolve(srcDir, manifest.runtimeScript);
  const rel = path.relative(srcDir, runtimeSrc);
  if (rel.startsWith('..') || path.isAbsolute(rel)) {
    console.error(`runtimeScript escapes plugin directory: ${manifest.runtimeScript}`);
    process.exit(1);
  }
  if (!fs.existsSync(runtimeSrc)) {
    console.error(`Missing declared runtimeScript: ${runtimeSrc}`);
    process.exit(1);
  }
  runtimeSource = fs.readFileSync(runtimeSrc, 'utf8');
  runtimeRel = rel.replace(/\\/g, '/');
  const runtimeDst = path.join(outDir, rel);
  fs.mkdirSync(path.dirname(runtimeDst), { recursive: true });
  fs.writeFileSync(runtimeDst, runtimeSource, 'utf8');
}

const sha256 = crypto
  .createHash('sha256')
  .update(manifestText)
  .update('\0')
  .update(runtimeSource)
  .digest('hex');

const bundle = {
  format: 'zuoyetie-plugin-bundle/v2',
  packedAt: new Date().toISOString(),
  sha256,
  manifest,
  files: runtimeSource ? { [runtimeRel]: runtimeSource } : {},
  ...(runtimeSource ? { runtimeSource } : {}),
};

const safeFile = `${manifest.id.replace(/[^a-z0-9._-]/gi, '_')}-${manifest.version || '1.0.0'}.ztplugin.json`;
const bundlePath = path.join(outDir, safeFile);
fs.writeFileSync(bundlePath, JSON.stringify(bundle, null, 2) + '\n', 'utf8');

console.log(`Packed ${manifest.id} v${manifest.version}`);
console.log(`  Local import : ${path.join(outDir, 'manifest.json')}`);
console.log(`  Central bundle: ${bundlePath}`);
console.log(`  SHA-256      : ${sha256}`);
