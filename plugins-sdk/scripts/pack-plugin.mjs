#!/usr/bin/env node
// Validates and packs a Zuoyetie TypeScript/manifest plugin directory into dist/.
import fs from 'node:fs';
import path from 'node:path';

const targetArg = process.argv[2];
if (!targetArg) {
  console.error('Usage: node plugins-sdk/scripts/pack-plugin.mjs <plugin-dir>');
  process.exit(1);
}

const srcDir = path.resolve(targetArg);
const manifestPath = path.join(srcDir, 'manifest.json');
if (!fs.existsSync(manifestPath)) {
  console.error(`Missing manifest.json in ${srcDir}`);
  process.exit(1);
}

const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
if (!manifest.id || !manifest.name) {
  console.error('Invalid manifest: "id" and "name" are required.');
  process.exit(1);
}

const outDir = path.join(srcDir, 'dist');
fs.mkdirSync(outDir, { recursive: true });
fs.writeFileSync(
  path.join(outDir, 'manifest.json'),
  JSON.stringify(manifest, null, 2) + '\n',
  'utf8',
);

if (manifest.runtimeScript) {
  const runtimeSrc = path.join(srcDir, manifest.runtimeScript);
  if (!fs.existsSync(runtimeSrc)) {
    console.error(`Missing declared runtimeScript: ${runtimeSrc}`);
    process.exit(1);
  }
  fs.copyFileSync(runtimeSrc, path.join(outDir, path.basename(runtimeSrc)));
}

console.log(`Packed plugin ${manifest.id} v${manifest.version || '1.0.0'} -> ${outDir}`);
