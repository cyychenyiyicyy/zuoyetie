const {spawn} = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const {once} = require('node:events');
const assert = require('node:assert/strict');
const win = process.platform === 'win32';
const dir = fs.mkdtempSync(path.join(process.env.RUNNER_TEMP, 'update test '));
const script = fs.readFileSync(path.join(__dirname,'../assets/update',win?'wait.ps1':'wait.sh'),'utf8');
const target = path.join(dir,win?'test package.cmd':'test package.deb');
const marker = path.join(dir,'started');
fs.writeFileSync(target,win?'@echo off\r\necho OK > "%~dp0started"\r\n':'test');
if(!win)fs.writeFileSync(path.join(dir,'xdg-open'),'#!/bin/sh\n[ "$1" = "$ZUOYETIE_PACKAGE" ] && echo OK > "$MARKER"\n',{mode:0o755});
async function run(){
  const parent=spawn(process.execPath,['-e','process.stdin.resume()'],{stdio:['pipe','ignore','inherit']});
  const args=win?['-NoProfile','-NonInteractive','-WindowStyle','Hidden','-Command',script]:['-c',script];
  const helper=spawn(win?'powershell.exe':'/bin/sh',args,{
    stdio:['ignore','pipe','inherit'],cwd:dir,
    env:{...process.env,PATH:dir+path.delimiter+process.env.PATH,
      ZUOYETIE_PARENT:String(parent.pid),ZUOYETIE_PACKAGE:target,MARKER:marker}
  });
  const exit=once(helper,'exit');
  try{
    const [out]=await Promise.race([once(helper.stdout,'data'),exit]);
    assert.equal(String(out).trim(),'READY');
    await new Promise(resolve=>setTimeout(resolve,400));
    assert.equal(fs.existsSync(marker),false);
  }finally{parent.stdin.end();}
  assert.equal((await exit)[0],0);
  for(let n=0;n<80 && !fs.existsSync(marker);n++)await new Promise(resolve=>setTimeout(resolve,100));
  assert.ok(fs.existsSync(marker));
  console.log('PASS package opened only after original PID exited');
}
run().catch(err=>{console.error(err);process.exitCode=1;});
