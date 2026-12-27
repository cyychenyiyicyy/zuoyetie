#!/usr/bin/env node
// Zero-dependency structural, asset, import, and architecture contract verifier
// for projects/zuoyetie (safe in both standard shells and DSH Windows sandbox).
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.resolve(__dirname, '..');
const failures = [];
const logs = [];

function check(label, ok, detail = '') {
  logs.push('  ' + (ok ? 'PASS  ' : 'FAIL  ') + label + (detail ? '  (' + detail + ')' : ''));
  if (!ok) failures.push(label + (detail ? ': ' + detail : ''));
}

function walk(dir, out = []) {
  if (!fs.existsSync(dir)) return out;
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) walk(p, out);
    else out.push(p);
  }
  return out;
}

// 1. Assets verification (9 textbooks = 250 lessons, 40 WebP bubble assets, icons)
const booksDir = path.join(ROOT, 'assets', 'books');
const bookFiles = fs.existsSync(booksDir)
  ? fs.readdirSync(booksDir).filter((f) => f.startsWith('books-') && f.endsWith('.json'))
  : [];
let lessonTotal = 0;
for (const bf of bookFiles) {
  const j = JSON.parse(fs.readFileSync(path.join(booksDir, bf), 'utf8'));
  lessonTotal += (j.lessons || []).length;
}
check('assets: 9 textbook catalogs', bookFiles.length === 9, `found ${bookFiles.length}`);
check('assets: 250 textbook lessons', lessonTotal === 250, `found ${lessonTotal}`);

const art = fs.readFileSync(path.join(ROOT,'lib/core/constants/bubble_themes.dart'),'utf8');
const assets = fs.readFileSync(path.join(ROOT,'pubspec.yaml'),'utf8');
const stickerIds = [...art.matchAll(/id:\s*'([a-z]+)'/g)].map((m) => m[1]);
const stickersDir = path.join(ROOT, 'assets', 'stickers');
let validStickerPngs = 0;
for (const sid of stickerIds) {
  const fp = path.join(stickersDir, `${sid}.png`);
  if (fs.existsSync(fp)) {
    const buf = fs.readFileSync(fp);
    if (buf.length > 24 && buf[0] === 0x89 && buf[1] === 0x50 && buf[2] === 0x4E && buf[3] === 0x47) {
      validStickerPngs++;
    }
  }
}
check('assets: 20 built-in transparent PNG stickers, legacy WebP excluded, offline author avatar included',
  (art.match(/^  BubbleThemeSpec\(/gm)||[]).length === 20 &&
  validStickerPngs === 20 &&
  assets.includes('assets/stickers/') &&
  assets.includes('assets/icons/author_avatar.png') &&
  !/bg-tex|^\s*- assets\/(icons\/)?\s*$/m.test(assets),
  `found ${validStickerPngs}/20 valid PNGs`);

// 2. Native runner architectural guards
const linuxMain = fs.readFileSync(path.join(ROOT, 'linux', 'runner', 'my_application.cc'), 'utf8');
check(
  'linux runner: Skia default (Impeller disabled unless ZUOYETIE_IMPELLER=1)',
  linuxMain.includes('fl_dart_project_set_enable_impeller') &&
    linuxMain.includes('ZUOYETIE_IMPELLER'),
);
check(
  'linux runner: supports --background silent launch & single instance',
  linuxMain.includes('--background') && linuxMain.includes('G_APPLICATION_FLAGS_NONE'),
);

const winMain = fs.readFileSync(path.join(ROOT, 'windows', 'runner', 'main.cpp'), 'utf8');
check(
  'windows runner: single-instance Win32 mutex guard',
  winMain.includes('ZuoyetieSingleInstanceMutex'),
);

const ciYaml = fs.readFileSync(
  path.join(ROOT, '.github', 'workflows', 'desktop-ci.yml'),
  'utf8',
);
check(
  'CI: Debian 10 container + GLIBC <= 2.28 objdump gate + xz deb',
  ciYaml.includes('debian:buster') &&
    ciYaml.includes('GLIBC_2\\.') &&
    ciYaml.includes('dpkg-deb -Zxz'),
);

// 3. Dart source hygiene: relative imports exist, balanced braces, no emoji in UI
const dartFiles = [
  ...walk(path.join(ROOT, 'lib')).filter((f) => f.endsWith('.dart')),
  ...walk(path.join(ROOT, 'test')).filter((f) => f.endsWith('.dart')),
];
check('dart source count', dartFiles.length >= 28, `found ${dartFiles.length} dart files`);

const emojiRe = /[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]/u;
let missingImports = 0;
let unbalancedFiles = 0;
let emojiHits = 0;

for (const f of dartFiles) {
  const txt = fs.readFileSync(f, 'utf8');
  const rel = path.relative(ROOT, f);

  // Check relative imports & package:zuoyetie/ imports
  for (const m of txt.matchAll(/import\s+'([^']+)'/g)) {
    const imp = m[1];
    if (imp.startsWith('package:zuoyetie/')) {
      const target = path.join(ROOT, 'lib', imp.slice('package:zuoyetie/'.length));
      if (!fs.existsSync(target)) {
        missingImports++;
        check(`import ${rel}`, false, `missing ${imp}`);
      }
    } else if (!imp.startsWith('dart:') && !imp.startsWith('package:')) {
      const target = path.resolve(path.dirname(f), imp);
      if (!fs.existsSync(target)) {
        missingImports++;
        check(`import ${rel}`, false, `missing relative ${imp}`);
      }
    }
  }

  // Strip strings and comments with a proper single-pass scanner to verify brace balance
  let openBraces = 0;
  let closeBraces = 0;
  let i = 0;
  while (i < txt.length) {
    const ch = txt[i];
    const next = txt[i + 1] || '';
    if (ch === '/' && next === '/') {
      i = txt.indexOf('\n', i);
      if (i < 0) break;
      continue;
    }
    if (ch === '/' && next === '*') {
      i = txt.indexOf('*/', i + 2);
      if (i < 0) break;
      i += 2;
      continue;
    }
    if (ch === "'" || ch === '"') {
      const triple = txt.slice(i, i + 3) === ch.repeat(3);
      const quote = triple ? ch.repeat(3) : ch;
      i += quote.length;
      while (i < txt.length) {
        if (!triple && txt[i] === '\\') {
          i += 2;
          continue;
        }
        if (txt.startsWith(quote, i)) {
          i += quote.length;
          break;
        }
        i++;
      }
      continue;
    }
    if (ch === '{') openBraces++;
    else if (ch === '}') closeBraces++;
    i++;
  }
  if (openBraces !== closeBraces) {
    unbalancedFiles++;
    check(`braces ${rel}`, false, `{=${openBraces} vs }=${closeBraces}`);
  }

  // No emoji rule in lib/ UI code
  if (rel.startsWith('lib') && emojiRe.test(txt)) {
    emojiHits++;
    check(`no-emoji ${rel}`, false, 'found emoji glyph in lib/');
  }
}

check('dart imports: all internal imports resolve', missingImports === 0);
check('dart syntax: balanced braces across all files', unbalancedFiles === 0);
check('UI rule: zero emoji glyphs in lib/', emojiHits === 0);

console.log('zuoyetie verifier: ' + ROOT);
console.log(logs.join('\n'));
console.log('');
console.log(failures.length ? `FAILED: ${failures.length} check(s)` : 'ALL CHECKS PASSED');
process.exit(failures.length ? 1 : 0);
