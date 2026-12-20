// Run on tag builds only. The desktop embeds the corresponding public key.
const {createHash,createPrivateKey,createPublicKey,sign}=require('node:crypto');
const {readFileSync,writeFileSync}=require('node:fs');
const {basename,join}=require('node:path');
const key=createPrivateKey(process.env.UPDATE_SIGNING_KEY || '');
const source=readFileSync(join(__dirname,'../lib/core/constants/app_constants.dart'),'utf8');
const pub=createPublicKey(key).export({format:'der',type:'spki'}).subarray(-32).toString('base64');
if(key.asymmetricKeyType!=='ed25519' || !source.includes("'"+pub+"'")) throw Error('Wrong release signing key');
for(const file of process.argv.slice(2)) {
  const sha=createHash('sha256').update(readFileSync(file)).digest('hex');
  if(readFileSync(file+'.sha256','utf8').split(/\s+/)[0]!==sha) throw Error('Checksum mismatch');
  writeFileSync(file+'.sig',sign(null,Buffer.from('release:v2:'+basename(file)+':'+sha),key).toString('base64'));
}
