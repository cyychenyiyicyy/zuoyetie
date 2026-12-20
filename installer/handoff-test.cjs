// Run production installers and update helpers with disposable HOME and a tiny
// executable that implements the same version/first-frame handshake as Flutter.
const {spawn,execFileSync}=require('node:child_process');
const fs=require('node:fs'),path=require('node:path'),http=require('node:http');
const {once}=require('node:events');
const {createHash}=require('node:crypto');
const assert=require('node:assert/strict');
const win=process.platform==='win32';
const workDir=process.env.RUNNER_TEMP || path.join(__dirname,'../.tmp');
fs.mkdirSync(workDir,{recursive:true});
const temp=fs.mkdtempSync(path.join(workDir,'zyt test '));
const home=path.join(temp,'home');
const cfg=path.join(home,'.config');
const app=path.join(home,win?'Zuoyetie/app':'.local/share/zuoyetie/app');
const env={...process.env,HOME:home,LOCALAPPDATA:home,APPDATA:cfg,XDG_CONFIG_HOME:cfg,
  ZYT_INVITE:'TEST1234',ZYT_TEST:temp,TEMP:temp,TMP:temp};
fs.mkdirSync(home);
const script=fs.readFileSync(path.join(__dirname,'../assets/update',win?'wait.ps1':'wait.sh'),'utf8');
const runtime=win?'powershell.exe':'/bin/bash';
function runFile(name,code) {
  const file=path.join(temp,name+(win?'.ps1':'.sh'));
  fs.writeFileSync(file,code);
  const args = name === 'update' ? (win ?
    ['-NoProfile','-NonInteractive','-EncodedCommand',Buffer.from(code,'utf16le').toString('base64')] :
    ['-c',code.replaceAll('\r\n','\n')]) :
    win?['-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',file]:[file];
  return spawn(name === 'update' && !win ? '/bin/sh' : runtime,args,
    {cwd:temp,env,windowsHide:true,stdio:['ignore','pipe','inherit']});
}
function makeBundle(version) {
  const dir=path.join(temp,version);
  fs.mkdirSync(path.join(dir,'data/flutter_assets'),{recursive:true});
  fs.writeFileSync(path.join(dir,'version'),version);
  if(version!=='invalid') {
    for(const file of ['data/icudtl.dat','data/flutter_assets/AssetManifest.bin',...(win?
      ['flutter_windows.dll','msvcp140.dll','data/app.so']:['lib/libflutter_linux_gtk.so','lib/libapp.so','zuoyetie.png','zuoyetie.bin'])]){
      fs.mkdirSync(path.dirname(path.join(dir,file)),{recursive:true});
      fs.writeFileSync(path.join(dir,file),'ok',{mode:0o755});
    }
    if(win){
      const source=path.join(temp,'test.cs');
      fs.writeFileSync(source,'using System; using System.IO; class Test { static void Main(){ string v=File.ReadAllText(Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"version")); File.AppendAllText(Path.Combine(Environment.GetEnvironmentVariable("ZYT_TEST"),"started"),v+"\\n"); if(v=="broken")return; string health=Environment.GetEnvironmentVariable("ZUOYETIE_HEALTH"); if(!String.IsNullOrEmpty(health))File.WriteAllText(health,v); System.Threading.Thread.Sleep(4000); } }');
      execFileSync(path.join(process.env.SystemRoot,'Microsoft.NET/Framework64/v4.0.30319/csc.exe'),
        ['/nologo','/target:winexe','/out:'+path.join(dir,'zuoyetie.exe'),source],{env,stdio:'inherit',windowsHide:true});
    }else{
      fs.writeFileSync(path.join(dir,'zuoyetie'),'#!/bin/sh\nv=$(cat "$(dirname "$0")/version")\necho "$v" >> "$ZYT_TEST/started"\n[ "$v" != broken ] || exit 1\nif [ -n "$ZUOYETIE_HEALTH" ]; then echo "$v" > "$ZUOYETIE_HEALTH"; fi\nsleep 4\n',{mode:0o755});
    }
  }
  const pkg=path.join(temp,version+(win?'.zip':'.tar.gz'));
  execFileSync('tar',win?['-acf',pkg,'-C',dir,'.']:['-czf',pkg,'-C',temp,version],{stdio:'inherit',windowsHide:true});
  return {pkg,sha:createHash('sha256').update(fs.readFileSync(pkg)).digest('hex')};
}
async function upgrade(version,expected) {
  const rollback = version === 'old';
  const {pkg,sha}=rollback?{pkg:'',sha:''}:makeBundle(version);
  const parent=spawn(process.execPath,['-e','process.stdin.resume()'],{stdio:['pipe','ignore','inherit'],windowsHide:true});
  Object.assign(env,{ZUOYETIE_APP_DIR:app,ZUOYETIE_PACKAGE:pkg,ZUOYETIE_SHA256:sha,ZUOYETIE_TARGET:version,
    ZUOYETIE_CURRENT:rollback?'new':'old',ZUOYETIE_ROLLBACK:rollback?'1':'0',ZUOYETIE_PARENT:String(parent.pid)});
  const child=runFile('update',script);
  const done=once(child,'exit');
  try{
    const [data]=await Promise.race([once(child.stdout,'data'),done]);
    const msg=String(data).trim();
    if(version==='invalid') assert.match(msg,/^ERROR/);
    else assert.equal(msg,'READY');
    assert.equal(fs.readFileSync(path.join(app,'version'),'utf8'),rollback?'new':'old');
  }finally{parent.stdin.end();}
  assert.equal((await done)[0],expected);
  assert.equal(fs.readFileSync(path.join(app,'version'),'utf8'),expected===0?version:'old');
  console.log('PASS',version);
}
async function main(){
  const {buildLinuxInstallScript,buildWindowsInstallScript}=await import('../companions/server/src/installers.mjs');
  const {pkg,sha}=makeBundle('old');
  const server=http.createServer((_,res)=>fs.createReadStream(pkg).pipe(res));
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  try {
    const origin='http://127.0.0.1:'+server.address().port;
    const build=win?buildWindowsInstallScript:buildLinuxInstallScript;
    const options={origin,version:'old',assetUrl:origin+'/download',assetSha256:sha,publicKey:'test-key'};
    const invalid=runFile('missing',build({origin}));
    invalid.stdout.resume();
    assert.notEqual((await once(invalid,'exit'))[0],0);
    // Isolate HKCU and the real Desktop during tests.
    const code=build(options).replace("[Environment]::GetFolderPath('Desktop')",'$env:ZYT_TEST')
      .replace(/^  Set-ItemProperty .*$/m,'  [IO.File]::WriteAllText("$env:ZYT_TEST\\autostart",$exe)');
    if(win){
      const failed=runFile('interrupted',code.replace('$shortcut.Save()', "throw 'Simulated shortcut error'"));
      failed.stdout.resume();
      assert.notEqual((await once(failed,'exit'))[0],0);
      assert.ok(fs.existsSync(path.join(app,'.install-pending')));
    }
    const install=runFile('install',code);
    install.stdout.on('data',data=>process.stdout.write(data));
    assert.equal((await once(install,'exit'))[0],0);
    assert.equal(fs.readFileSync(path.join(app,'.version'),'utf8'),'old');
    assert.ok(!fs.existsSync(path.join(app,'.install-pending')));
    if(win) assert.ok(fs.statSync(path.join(temp,'作业帖.lnk')).size>0);
    const preset=JSON.parse(fs.readFileSync(path.join(cfg,'zuoyetie/enrollment.json'),'utf8'));
    assert.equal(preset.inviteCode,'TEST1234');
    assert.equal(preset.signingPublicKey,'test-key');
    assert.ok(fs.existsSync(win?path.join(temp,'autostart'):path.join(cfg,'autostart/zuoyetie.desktop')));
    await new Promise(resolve=>setTimeout(resolve,2500));
    await upgrade('invalid',1);
    await upgrade('broken',3);
    await new Promise(resolve=>setTimeout(resolve,4500));
    await upgrade('new',0);
    await new Promise(resolve=>setTimeout(resolve,4500));
    await upgrade('old',0);
    assert.deepEqual(fs.readFileSync(path.join(temp,'started'),'utf8').trim().split(/\r?\n/),['old','broken','old','new','old']);
    console.log('PASS install, launch, invalid bundle, rollback, healthy update, offline local restore');
  } finally {server.close();}
}
main().catch(e=>{console.error(e);process.exitCode=1;});
