import test from 'node:test';
import assert from 'node:assert/strict';
import { readZipBuffer, writeZipBuffer, validateManifest, definePlugin } from '../sdk/index.mjs';

test('v3 manifest, setting references and hook phases match the desktop', () => {
  const m = definePlugin({id:'org.test', name:'test', version:'1.0.0', permissions:['hooks:listen']});
  assert.equal(m.schemaVersion, 3);
  assert.equal(validateManifest(m).ok, true);
  for (const bad of [
    {version:'1.0.0/extra'},
    {hooks:[{id:'add', event:'homework.beforeAdd', mode:'after'}]},
    {permissions:['sync:provider'], syncProviders:[{id:'demo', name:'demo', settingKeys:['unknown']}]},
  ]) assert.equal(validateManifest({...m, ...bad}).ok, false);
});

test('archive budget, names, local header and CRC are enforced', () => {
  const zip = writeZipBuffer({'demo/manifest.json':'a'.repeat(500)});
  assert.equal(readZipBuffer(zip)['manifest.json'].length, 500);
  for (const key of ['../a', 'C:/a', 'x:y', 'aux.txt', '/a']) {
    assert.throws(() => writeZipBuffer({[key]:'x'}));
  }
  assert.throws(() => writeZipBuffer({a:'1', A:'2'}));
  assert.throws(() => writeZipBuffer(Object.fromEntries(Array.from({length:201}, (_,i)=>[i,'']))));
  const cd = zip.readUInt32LE(zip.length - 6);
  for (const index of [30, cd+16, cd+24]) {
    const bad = Buffer.from(zip);
    bad[index] ^= 128;
    assert.throws(() => readZipBuffer(bad));
  }
});
