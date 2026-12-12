// Export the Remotion ZuoyetieAppIcon vector to all desktop packaging targets.
// Run with @resvg/resvg-js 2.6.2 on NODE_PATH.
const fs = require('node:fs');
const path = require('node:path');
const { Resvg } = require('@resvg/resvg-js');
const dir = path.resolve(__dirname, '../assets/icons');
const source = fs.readFileSync(path.join(dir, 'brand.svg'));
function render(size) {
  return new Resvg(source, { fitTo: { mode: 'width', value: size }}).render().asPng();
}
for (const name of fs.readdirSync(dir)) {
  const match = /^(icon|tray)(\d*)\.png$/.exec(name);
  if (match) fs.writeFileSync(path.join(dir,name),render(+match[2] || (match[1]==='icon'?512:32)));
}
const sizes = [16,24,32,48,64,128,256];
const header = Buffer.alloc(6+16*sizes.length);
header.writeUInt16LE(1,2);
header.writeUInt16LE(sizes.length,4);
let offset=header.length;
const frames=sizes.map((size,i)=>{
  const pos=6+i*16;
  const png=render(size);
  header[pos]=header[pos+1]=size%256;
  header.writeUInt16LE(1,pos+4);
  header.writeUInt16LE(32,pos+6);
  header.writeUInt32LE(png.length,pos+8);
  header.writeUInt32LE(offset,pos+12);
  offset+=png.length;
  return png;
});
const ico=Buffer.concat([header,...frames]);
fs.writeFileSync(path.join(dir,'tray.ico'),ico);
fs.writeFileSync(path.resolve(__dirname,'../windows/runner/resources/app_icon.ico'),ico);
