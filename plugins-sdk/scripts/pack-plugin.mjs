#!/usr/bin/env node
/**
 * Validates and packs a Zuoyetie v3 plugin into:
 *   1. dist/<id>-<version>.ztp — Single-file standard ZIP plugin package (ClassIsland .cipx-style)
 *   2. dist/<id>-<version>.ztplugin.json — Legacy JSON bundle with SHA-256 for Central Control Admin Console
 *
 * Usage:
 *   node plugins-sdk/scripts/pack-plugin.mjs <plugin-dir> [--out <output-dir>]
 */
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { validateManifest, writeZipBuffer } from '../sdk/index.mjs';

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

// Collect all plugin files (excluding dist/, node_modules/, dotfiles)
const archiveEntries = {};
const filesSha256 = {};
const textFiles = {};

function collectFiles(dir, relPrefix = '', depth = 0) {
  if (depth > 6) throw new Error('Plugin directory too deep');
  for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
    if (ent.name.startsWith('.') || ent.name === 'node_modules' || ent.name === 'dist') continue;
    const full = path.join(dir, ent.name);
    const rel = relPrefix ? `${relPrefix}/${ent.name}` : ent.name;
    if (full === outDir || rel === 'package-meta.json') continue;
    if (ent.isDirectory()) {
      collectFiles(full, rel, depth + 1);
    } else if (ent.isFile()) {
      if (fs.statSync(full).size > 10 * 1024 * 1024) throw new Error('Plugin file too large: ' + rel);
      const buf = fs.readFileSync(full);
      archiveEntries[rel] = buf;
      filesSha256[rel] = crypto.createHash('sha256').update(buf).digest('hex');
      if (rel !== 'manifest.json' && /\.(m?js|cjs|ts|json|md|txt|svg|css)$/i.test(rel)) {
        textFiles[rel] = buf.toString('utf8');
      }
    }
  }
}

if (manifest.extension) {
  const raw = Buffer.from(JSON.stringify(manifest));
  archiveEntries['manifest.json'] = raw;
  filesSha256['manifest.json'] = crypto.createHash('sha256').update(raw).digest('hex');
} else collectFiles(srcDir);

let runtimeSource = '';
let runtimeRel = '';
if (manifest.runtimeScript) {
  const runtimeSrc = path.resolve(srcDir, manifest.runtimeScript);
  const rel = path.relative(srcDir, runtimeSrc).replace(/\\/g, '/');
  if (rel.startsWith('..') || path.isAbsolute(rel)) {
    console.error(`runtimeScript escapes plugin directory: ${manifest.runtimeScript}`);
    process.exit(1);
  }
  if (!Object.hasOwn(archiveEntries, rel)) {
    console.error(`Missing declared runtimeScript: ${runtimeSrc}`);
    process.exit(1);
  }
  runtimeSource = archiveEntries[rel].toString('utf8');
  runtimeRel = rel;
}

const meta = {
  format: 'zuoyetie-plugin-package/v3',
  id: manifest.id,
  version: manifest.version || '1.0.0',
  packedAt: new Date().toISOString(),
  filesSha256,
};
archiveEntries['package-meta.json'] = Buffer.from(JSON.stringify(meta, null, 2) + '\n', 'utf8');

const safeBase = `${manifest.id.replace(/[^a-z0-9._-]/gi, '_')}-${manifest.version || '1.0.0'}`;
const ztpPath = path.join(outDir, `${safeBase}.ztp`);
const ztpBuffer = writeZipBuffer(archiveEntries, { portable: !!manifest.extension });
fs.writeFileSync(ztpPath, ztpBuffer);
const ztpSha256 = crypto.createHash('sha256').update(ztpBuffer).digest('hex');

// Backward-compatible Central Control JSON bundle
const manifestText = JSON.stringify(manifest, null, 2) + '\n';
const bundleSha256 = crypto
  .createHash('sha256')
  .update(manifestText)
  .update('\0')
  .update(runtimeSource)
  .digest('hex');
const bundle = {
  format: 'zuoyetie-plugin-bundle/v2',
  packedAt: meta.packedAt,
  sha256: bundleSha256,
  ztpSha256,
  manifest,
  files: runtimeSource ? { ...textFiles, [runtimeRel]: runtimeSource } : textFiles,
  ...(runtimeSource ? { runtimeSource } : {}),
};
const bundlePath = path.join(outDir, `${safeBase}.ztplugin.json`);
fs.writeFileSync(bundlePath, JSON.stringify(bundle, null, 2) + '\n', 'utf8');

console.log(`Packed ${manifest.id} v${manifest.version}`);
console.log(`  Single-file .ztp : ${ztpPath} (${ztpBuffer.length} bytes, sha256=${ztpSha256})`);
console.log(`  Central JSON     : ${bundlePath}`);
