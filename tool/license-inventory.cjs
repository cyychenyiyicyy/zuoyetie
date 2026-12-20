// Run after flutter pub get in the desktop and Android checkouts.
const fs = require('node:fs');
const path = require('node:path');
const {pathToFileURL, fileURLToPath} = require('node:url');
const root = path.join(__dirname, '..');
const rows = new Map();
function identify(text) {
  if (/Apache License,?(\s+Version)?\s*2\.0|apache\.org\/licenses\/LICENSE-2\.0/i.test(text)) return 'Apache-2.0';
  if (/permission is hereby granted, free of charge/i.test(text)) return 'MIT';
  if (/redistribution and use in source and binary forms/i.test(text))
    return /neither the name|nor the names|name of .* may not/i.test(text) ? 'BSD-3-Clause' : 'BSD-2-Clause';
  return '请查阅原文';
}
for (const [dir, client] of [['.', '桌面'],['companions/android','安卓']]) {
  const base = path.join(root,dir);
  const config = path.join(base,'.dart_tool/package_config.json');
  const {packages} = JSON.parse(fs.readFileSync(config,'utf8'));
  const lock = fs.readFileSync(path.join(base,'pubspec.lock'),'utf8').replaceAll('\r\n','\n');
  for(const section of lock.split(/\n(?=  \w+:)/).slice(1)) {
    if (!section.includes('source: hosted')) continue;
    const name = section.match(/^  (\w+):/)[1];
    const version = section.match(/version: "([^"]+)"/)[1];
    const entry = packages.find(p => p.name === name);
    const dirPath = fileURLToPath(new URL(entry.rootUri,pathToFileURL(config)));
    if (path.basename(dirPath) !== name+'-'+version) throw Error('Stale package_config for '+name);
    const licenseFile = fs.readdirSync(dirPath).find(f => /^LICEN[CS]E(\.(txt|md))?$/i.test(f));
    if (!licenseFile) throw Error('Missing license for '+name);
    const license = fs.readFileSync(path.join(dirPath,licenseFile),'utf8');
    const key = name+'@'+version;
    const row = rows.get(key) || {name,version,clients:[],license:identify(license)};
    row.clients.push(client+(section.includes('dependency: transitive')?'传递':section.includes('direct dev')?'开发':'直接'));
    rows.set(key,row);
  }
}
const output = path.join(root,'THIRD-PARTY-NOTICES.md');
const header = fs.readFileSync(output,'utf8').split('<!-- inventory -->')[0];
const table = ['<!-- inventory -->','## pub.dev 依赖明细','',
  '以下 '+rows.size+' 个包版本来自两端 pubspec.lock。许可类型由 tool/license-inventory.cjs 根据对应版本 LICENSE 的文字识别。复合条款及版权声明以链接原文为准，应用内的开源许可页提供 Flutter 汇总的声明。','',
  '| 包名 | 版本 | 使用范围 | 许可原文 |','| --- | --- | --- | --- |'];
for (const [,row] of [...rows].sort(([a],[b])=>a.localeCompare(b,'en'))) {
  const {name,version,clients,license} = row;
  table.push('| '+name+' | '+version+' | '+clients.join('、')+' | ['+license+'](https://pub.dev/packages/'+name+'/versions/'+version+'/license) |');
  if (license==='请查阅原文') console.log(name,version);
}
fs.writeFileSync(output, header.trimEnd()+'\n\n'+table.join('\n')+'\n');
console.log(rows.size,'locked hosted versions');
