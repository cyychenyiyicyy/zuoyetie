// Author-time only. The shipped .ztp has no executable files.
import fs from 'node:fs';
const read = file => JSON.parse(fs.readFileSync(new URL(file,import.meta.url),'utf8'));
const theme = read('dawn.json');
const wishes = read('wishes.json');
const red='#AB2839', gold='#CD9454', ink='#382425';
const rect=(x,y,w,h,fill,radius=0,stroke=0)=>({kind:'rect',x,y,w,h,fill,radius,stroke});
const text=(x,y,w,h,value,font,fill=ink,weight=600,align=.5)=>({kind:'text',x,y,w,h,text:value,font,fill,weight,align});
const group=(x,y,children,props={})=>({kind:'group',x,y,children,...props});
const choose=(expr,a,b)=>['if',expr,a,b], lt=(x,y)=>['lt',x,y], mult=(x,y)=>['*',x,y];
const vars={
  end:['iso','@settings.targetDate'],
  left:['max',0,['-','@end','@now']],
  secs:['ceil',['/','@left',1000]],
  days:['floor',['/','@secs',86400]],
  phase:['%','@now',1000],
  turn:choose('@reduce',1,['ease',['/','@phase',420]]),
  angle:mult('@turn',-Math.PI),
  beat:['%','@now',4200],
  roll:choose('@reduce',1,['ease',['/','@beat',560]]),
  index:['+',['floor',['/','@now',4200]],'@settings.initialWishIndex'],
  previous:['-','@index',1],
};
const data={
  images:wishes.map((_,i)=>'art'+i),
  lines:wishes.map(w=>w.text),
};
// Only the two moving halves hinge. The rest of the face stays still.
function tile(i) {
  const face=i===1?ink:red;
  function number(sec) {
    const units=[86400,3600,60,1].slice(i,i+2);
    const digit=j=>['%', ['floor',['/',sec,units[j]]],j+i===0?100:j+i===1?24:60];
    return ['format',choose('@days',digit(0),digit(1)),2];
  }
  function half(top,old,moving) {
    const source=old?choose('@secs',['+','@secs',1],0):'@secs';
    const num=number(source);
    const changed=['-',1,['eq',number('@secs'),number(choose('@secs',['+','@secs',1],0))]];
    const visible=mult(changed,old?lt('@turn',.5):lt(.49999,'@turn'));
    return group(0,0,[
      rect(-51,-55,102,110,top?'#FFFDF9':'#F7ECE4',16),
      text(-48,-53,96,105,num,65,face,800),
    ],{clip:[-52,top?-57:0,104,57],...(moving?{rx:old?'@angle':['+',Math.PI,'@angle'],when:visible}:{})});
  }
  return group(300+i*126,143,[
    rect(-53,-51,106,112,'#30A55937',18),
    half(true,false,false),half(false,true,false),
    half(true,true,true),half(false,false,true),
    rect(-51,-55,102,110,'#DEBFA2',16,1.2),
    rect(-51,-1.1,102,2.2,'#A9D2A879'),
    rect(-52,-7,5,14,gold,2),rect(47,-7,5,14,gold,2),
    text(-50,62,100,30,choose('@days',['天','时','分'][i],['时','分','秒'][i]),21,'#775246'),
  ]);
}
const image=(i,alpha)=>({kind:'image',x:22,y:14,w:213,h:215,asset:['at','images',i],alpha});
const draw=[
  rect(2,2,676,326,'#FFFEFC',32),
  rect(3,3,674,324,'#EBCFBC',31,2),
  rect(126,2,428,4,'#DAA05B',2),
  rect(268,2,144,4,red,2),
  image('@previous',['-',1,'@roll']),image('@index','@roll'),
  text(246,19,360,56,choose('@secs','距离 2027 元旦','2027 元旦快乐'),37,red,800),
  ...[0,1,2].map(tile),
  rect(41,248,594,1,'#EBD8C7'),
  rect(240,236,200,25,'#FFFEFC'),
  text(240,233,200,30,'2027  我的心愿',19,'#936644',500),
  text(39,268,102,46,'愿今年',32,red,800),
  group(155,268,[
    text(0,mult(-50,'@roll'),493,46,['at','lines','@previous'],32,ink,700,0),
    text(0,['-',50,mult(50,'@roll')],493,46,['at','lines','@index'],32,ink,700,0),
  ],{clip:[0,0,493,46]}),
];
// Assign the shortest two subjects to horizontal bands, split others across sides.
const side=['%', '@i',2];
const bands=lt('@i',['-','@count',2]);
const rows=['floor',['/',['-',['-','@count',1],side],2]];
const layout=[
  {min:4,max:12,stage:[.307,.31,.386,.38],
    card:[
      choose(bands,mult(side,.693),.307),
      choose(bands,['/',['floor',['/','@i',2]],rows],choose(['eq','@i',['-','@count',2]],0,.69)),
      choose(bands,.307,.386),choose(bands,['/',1,rows],.31)
    ]},
  {min:1,max:3,stage:[.307,.24,.386,.52],
    card:[mult(side,.693),choose(lt('@i',2),0,.5),.307,
      choose(['eq','@count',3],choose(side,1,.5),1)]},
];
const manifest={
  schemaVersion:3,id:'studio.dawn-2027',version:'1.0.0',name:'晨光序 · 2027',author:'作业帖',
  description:'晨曦绯霞、香槟金与九个心愿。北京时间零点送上祝福。',
  permissions:['ui:slots','ui:override','theme:write','settings:register'],
  settings:[
    {key:'targetDate',type:'text',label:'目标时刻',defaultValue:'2027-01-01T00:00:00+08:00'},
    {key:'initialWishIndex',type:'number',label:'插画顺序偏移',min:0,max:8,step:1,defaultValue:0},
  ],
  extension:{api:1,theme,layout,vars,data,
    assets:Object.fromEntries(wishes.map((w,i)=>['art'+i,w.image.split(',')[1]])),
    views:[
      {slot:'stage',size:[680,330],fit:'stretch',fps:60,
        animate:['+',mult(lt('@phase',450),'@secs'),lt('@beat',590)],draw},
      {slot:'card',size:[600,350],fit:'stretch',draw:[
        rect(56,0,488,2,'#64DDA672',1),rect(244,0,112,2,'#90B6373F',1)
      ]},
    ]},
};
fs.writeFileSync(new URL('manifest.json',import.meta.url),JSON.stringify(manifest)+'\n');
