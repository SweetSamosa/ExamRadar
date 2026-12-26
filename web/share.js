window.radarShare = async function(data) {
 const exam=JSON.parse(data);
 const link=exam.url||'https://examradar-686ed.web.app/';
 const dates=exam.dates.length?exam.dates:[['Registration','Dates unconfirmed']];
 const text=[exam.name,exam.org+' · '+exam.state,exam.stage,...dates.map(row=>row.join(' · ')),exam.url?'Official link':'ExamRadar · Official link unavailable',link].join('\n');
 const modal=document.createElement('dialog');
 modal.style.cssText='background:#f4f6f3;width:min(400px,93vw);max-height:92dvh;padding:14px;border:none;border-radius:24px;color:#123b36;font:16px system-ui;box-sizing:border-box';
 modal.setAttribute('aria-label','Share exam');
 modal.innerHTML='<div style="display:flex;align-items:center;justify-content:space-between;padding:0 5px 10px"><strong>Share exam</strong><button aria-label="Close" style="border:none;background:none;font-size:24px;color:#123b36;cursor:pointer">×</button></div><canvas style="display:block;width:100%;height:auto;border-radius:16px"></canvas><a target="_blank" rel="noopener" style="display:block;margin:10px 4px;color:#086f5d;overflow-wrap:anywhere;font-size:13px"></a><div style="display:flex;gap:6px;flex-wrap:wrap"></div><small role="status"></small>';
 document.body.appendChild(modal);
 modal.querySelector('button').onclick=()=>modal.close();
 modal.onclose=()=>modal.remove();
 const anchor=modal.querySelector('a');
 anchor.href=link;anchor.textContent=(exam.url?'Official link · ':'ExamRadar · ')+new URL(link).host;
 const canvas=modal.querySelector('canvas'),c=canvas.getContext('2d');
 canvas.width=1080;canvas.height=1350;
 function paint(){
  let y=0;
  function box(x,top,w,h,r,color){c.fillStyle=color;c.beginPath();c.roundRect(x,top,w,h,r);c.fill()}
  function write(s,x,top,size,weight=500,color='#123b36',width=938){
   c.font=weight+' '+size+'px system-ui';c.fillStyle=color;c.fillText(s,x,top,width);
  }
  function wrapped(s,size,max,weight=700,color='#123b36'){
   c.font=weight+' '+size+'px system-ui';
   let line='',lines=[];
   for(const word of s.split(/\s+/)){
    if(line && c.measureText(line+' '+word).width>940){lines.push(line);line=''}
    line+=(line?' ':'')+word;
   }
   lines.push(line);
   if(lines.length>max){lines.length=max;lines[max-1]+='…'}
   for(const l of lines){write(l,68,y,size,weight,color);y+=size+10}
  }
  box(0,0,1080,canvas.height,0,'#123b36');
  for(const r of [110,180,250]){c.beginPath();c.arc(990,15,r,0,Math.PI*2);c.lineWidth=3;c.strokeStyle='#296259';c.stroke()}
  write('◉  ExamRadar',64,101,53,800,'#c7f890');
  write(exam.state,554,97,34,600,'white',450);
  box(32,166,1016,canvas.height-198,40,'#fff');
  write(exam.stage.toUpperCase(),68,253,34,800,'#086f5d');
  y=349;wrapped(exam.name,61,3,800);
  y+=5;wrapped(exam.org,37,2,600,'#426860');
  y+=8;
  for(const [label,v] of dates){
   box(63,y,954,92,20,'#edf6f2');
   write(label,89,y+58,32,500,'#426860',395);
   write(v,493,y+58,33,750,'#123b36',498);y+=105;
  }
  y+=50;write(exam.url?'OFFICIAL WEBSITE / NOTICE':'EXAMRADAR · OFFICIAL LINK PENDING',69,y,28,750,'#086f5d');
  y+=53;
  const shown=link.length>96?new URL(link).host+' · Full link in share text':link;
  for(let j=0;j<shown.length;j+=48){write(shown.slice(j,j+48),68,y,33,650);y+=42}
  y+=16;write('Check the latest official notice'+(exam.asOf?'   ·   Feed '+exam.asOf:''),68,y,27,500,'#526e68');
  return y+80;
 }
 canvas.height=paint();paint();
 modal.showModal();
 const blob=await new Promise(res=>canvas.toBlob(res,'image/png'));
 const file=new File([blob],'ExamRadar.png',{type:'image/png'});
 const note=modal.querySelector('small');
 const action=(label,fn)=>{
   const b=document.createElement('button');b.textContent=label;
   b.style.cssText='cursor:pointer;background:#086f5d;color:white;font:600 14px system-ui;border:0;border-radius:30px;padding:13px 14px;flex:auto';
   b.onclick=fn;modal.querySelector('div:last-of-type').appendChild(b);
 };
 if(navigator.share)action('Share',async()=>{
   try{
     const payload={title:exam.name,text};
     if(navigator.canShare?.({files:[file]}))payload.files=[file];
     await navigator.share(payload);
   }catch(e){if(e.name!=='AbortError')note.textContent='Use Download and Copy details to share.'}
 });
 action('Download PNG',()=>{const a=document.createElement('a');a.href=URL.createObjectURL(blob);a.download=file.name;a.click();setTimeout(()=>URL.revokeObjectURL(a.href),30000)});
 action('Copy details',async()=>{try{await navigator.clipboard.writeText(text);note.textContent='Details and link copied.'}catch{window.prompt('Copy exam details',text)}});
};