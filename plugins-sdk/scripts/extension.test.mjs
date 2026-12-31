import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import {validateManifest,readZipBuffer,writeZipBuffer} from '../sdk/index.mjs';
const sample = name => JSON.parse(fs.readFileSync(new URL('../examples/'+name+'/manifest.json',import.meta.url)));
for (const name of ['focus','newyear-2027-unified']) {
  test(name+' is a portable, script-free bundle',()=>{
    const manifest=sample(name);
    assert.deepEqual(validateManifest(manifest).errors,[]);
    const zip=writeZipBuffer({'manifest.json':JSON.stringify(manifest)},{portable:true});
    assert.equal(zip.readUInt16LE(8),0);
    assert.deepEqual(JSON.parse(readZipBuffer(zip)['manifest.json']),manifest);
    assert.doesNotMatch(JSON.stringify(manifest),/splitFlap|carousel|board\.center|runtimeScript/);
  });
}
test('validation rejects mixed runtimes, ungranted actions, oversized scenes and unknown opcodes',()=>{
  for (const change of [
    m=>m.runtimeScript='run.js', m=>m.permissions.push('network:fetch'),
    m=>m.permissions.pop(), m=>m.extension.views[0].fps=61,
    m=>m.extension.views[0].draw=Array(221).fill({kind:'ellipse'}),
    m=>m.extension.assets={art:'../logo.png'}, m=>m.extension.vars={attack:['eval','1']},
    m=>m.extension.views[0].taps[0].key='__hostNodeVersion',
  ]) {
    const m=sample('focus');
    change(m);
    assert.equal(validateManifest(m).ok,false);
  }
});
