const $=id=>document.getElementById(id);
const {roles,tags,mains,order,hardJump,forced,longest,estimate,signature,samples,median,validate}=Flow;
const esc=v=>String(v??'').replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
const nameOf=l=>l.ko?.name??l.name;
const base=FLOW_DATA.baseline, ref=new Map(base.map(l=>[l.id,l]));
const blank=(levels=base)=>({version:'67-v1',levels:structuredClone(levels),per:12,cost:10});
let plan=blank(), selected='p-09', ordered, main, focus, view, before;
let historyStack=[], times=new Map(), fileCount=0, logTrial='';
const actual=l=>median(times.get(l.id+'|'+signature(l)));
const options=(pairs,value)=>pairs.map(([k,v])=>'<option value="'+esc(k)+'" '+(k===value?'selected':'')+'>'+esc(v)+'</option>').join('');
const changed=l=>{
  const b=ref.get(l.id);
  return !b||l.number!==b.label||l.chapter!==b.chapter||signature(l)!==signature(b)||l.role!==b.role||
    l.intent!==b.intent||l.seconds!=null||l.parent!==b.parent||nameOf(l)!==nameOf(b)||l.guide!==b.guide||
    ['par','bits','safe','total','hidden','ways','tools'].some(k=>b[k]!==l[k]);
};
const pickButton=l=>'<button data-pick="'+esc(l.id)+'">'+esc(l.number)+'</button>';
function message(t){$('status').textContent=t}
function commit(next,id,msg,all=false,chapter=null){
  validate(next);
  historyStack.push({plan,selected,chapter:$('chapter').value});
  if(historyStack.length>80)historyStack.shift();
  plan=next;selected=id;
  if(chapter!==null)$('chapter').value=chapter;
  if(all)$('chapter').value='';
  render();message(msg);
}
function selectLevel(id){
  selected=id;
  if($('chapter').value!==''&&ordered.find(l=>l.id===id).chapter!==$('chapter').value)$('chapter').value='';
  render();
}
const sum=(list,p)=>list.reduce((n,l)=>n+estimate(l,p),0);
const duration=s=>Math.floor(s/60)+'분 '+s%60+'초';
const countJumps=a=>a.filter((l,i)=>hardJump(a,i)).length;
function summary(){
  const orig=mains(base),removed=base.filter(l=>!ordered.some(x=>x.id===l.id));
  const stats=[
    ['메인 / Extra',main.length+' / '+(ordered.length-main.length),'기준 64 / 3'],
    ['변경 · 추가 · 제외',ordered.filter(l=>ref.has(l.id)&&changed(l)).length+' · '+ordered.filter(l=>!ref.has(l.id)).length+' · '+removed.length,'번호 변경 포함'],
    ['부담 급상승',countJumps(main)+'곳','기준 '+countJumps(orig)+'곳 · +3비트 이상'],
    ['첫 수 강제 최장 연속',longest(main)+'판','기준 '+longest(orig)+'판 · 가상 판 제외'],
    ['메인 시간 가정',duration(sum(main,plan)),'기준 '+duration(sum(orig,plan))+' · 실측 아님']
  ];
  $('kpis').innerHTML=stats.map(([k,v,n])=>'<div>'+k+'<b>'+v+'</b>'+n+'</div>').join('');
  $('scale').textContent='메인 '+view.length+'판 · '+duration(sum(view,plan))+' / 기준 '+duration(sum(before,plan));
  if(removed.length)$('scale').textContent+=' · 제외 '+removed.map(l=>l.label).join(', ');
}
function plot(){
  const metric=$('metric').value;
  const value=l=>metric==='time'?estimate(l,plan):metric==='actual'?actual(l):l[metric]??null;
  const max=Math.max(1,Math.ceil(Math.max(...[...view,...before].map(l=>value(l)??0))/4)*4);
  const n=Math.max(view.length,before.length,1), w=Math.max(700,$('chart').parentElement.clientWidth-2,n*17+60);
  const dx=(w-52)/n, x=i=>42+dx*(i+.5), y=v=>204-172*v/max;
  let html='<svg width="'+w+'" height="248" role="group" aria-label="지역별 진행 순서 비교" style="min-width:'+w+'px">';
  for(let j=0;j<=4;j++){
    const v=j*max/4;
    html+='<path d="M42 '+y(v)+'H'+(w-10)+'" stroke="#2b4154"/><text x="34" text-anchor="end" y="'+(y(v)+4)+'">'+v+'</text>';
  }
  for(let i=0;i<view.length;){
    let j=i+1;while(j<view.length&&view[j].chapter===view[i].chapter)j++;
    const left=x(i)-dx/2;
    html+='<path stroke="#415569" d="M'+left+' 22V211"/><text text-anchor="middle" x="'+(left+dx*(j-i)/2)+'" y="232">'+esc(view[i].number.split('-')[0]+' '+view[i].region)+'</text>';
    i=j;
  }
  for(const [a,color,dash] of [[before,'#a2b6d0','6 5'],[view,'#ffda8d','none']]){
    let path='',start=true;
    a.forEach((l,i)=>{
      const v=value(l);
      if(v==null){start=true;return}
      path+=(start?'M':'L')+x(i)+' '+y(v)+' ';start=false;
      html+='<circle cx="'+x(i)+'" cy="'+y(v)+'" r="'+(a===view?3.6:2.3)+'" fill="'+color+'"/>';
    });
    html+='<path d="'+path+'" stroke="'+color+'" stroke-width="2" stroke-dasharray="'+dash+'" fill="none"/>';
  }
  view.forEach((l,i)=>{
    const pos=x(i),v=value(l),old=before[i],isSelected=l.id===focus.id;
    if(isSelected)html+='<rect x="'+(pos-dx/2)+'" y="21" width="'+dx+'" height="191" fill="#ffda8d19"/><path stroke="#ffda8d" d="M'+pos+' 22V211"/>';
    const label=l.number+' '+nameOf(l)+' · '+(v??'자료 없음')+' / 기준 '+(old?old.label+' '+nameOf(old)+' · '+(value(old)??'자료 없음'):'없음');
    html+='<g tabindex="0" role="button" aria-label="'+esc(label)+'" data-pick="'+esc(l.id)+'"><title>'+esc(label)+'</title>';
    if(hardJump(main,main.indexOf(l)))html+='<path fill="#ff9986" d="M'+pos+' 4l5 10h-10Z"/>';
    if(!ref.has(l.id))html+='<path fill="#78e1cc" d="M'+pos+' 16l5 5-5 5-5-5Z"/>';
    html+='<rect x="'+(pos-dx/2)+'" width="'+dx+'" height="214" fill="transparent"/></g>';
  });
  $('chart').innerHTML=html+'</svg>';
  const j=view.indexOf(focus),old=before[j];
  $('hint').textContent=(metric==='actual'&&!times.size?'기록을 불러오면 실측값이 표시됩니다. ':'')+
    (j<0?'Extra · '+focus.number+' / 메인 경로에 포함되지 않음':focus.number+' '+nameOf(focus)+' · '+(value(focus)??'자료 없음')+'　/　같은 순번의 기준 '+(old?old.label+' '+nameOf(old)+' · '+(value(old)??'자료 없음'):'없음'))+
    '　|　비트는 무작위 행동 모형의 지표이며 사람의 성공률과 다릅니다.';
}
function spacing(){
  const tag=$('tag').value;
  let prev=-1,parts=[];
  view.forEach((l,i)=>{
    if(!l.tags.includes(tag))return;
    parts.push((prev<0?'첫 등장 ':i===prev+1?' → ':'　'+(i-prev-1)+'판 뒤 ')+pickButton(l));
    prev=i;
  });
  const gaps=a=>a.flatMap((l,i)=>l.tags.includes(tag)?[i]:[]).reduce((s,i)=>({last:i,max:s.last<0?0:Math.max(s.max,i-s.last-1)}),{last:-1,max:0});
  const freq=a=>a.filter(l=>l.tags.includes(tag)).length;
  const desc=a=>freq(a)+'회 · 최장 공백 '+(freq(a)<2?'—':gaps(a).max+'판');
  $('spacing').innerHTML='<p>비교안 '+desc(view)+'　/　기준 '+desc(before)+'</p>'+(parts.join('')||'등장하지 않음');
  const jumps=view.filter(l=>hardJump(main,main.indexOf(l)));
  const late=view.filter(l=>l.hidden>=5);
  const warnings=[];
  for(const tag of tags){
    const a=main.find(l=>l.tags.includes(tag)),b=mains(base).find(l=>l.tags.includes(tag));
    if(a?.id!==b?.id)warnings.push(tag+' 첫 등장 '+(b?.label??'없음')+' → '+(a?pickButton(a):'없음'));
  }
  $('alerts').innerHTML='<p>직전 판보다 3비트 이상 증가</p>'+ (jumps.map(l=>pickButton(l)+' +'+(l.bits-main[main.indexOf(l)-1].bits).toFixed(1)).join('　')||'없음')+
    '<p>이미 막혔지만 계속 둘 수 있는 첫 오답 5개 이상</p>'+(late.map(pickButton).join('')||'없음')+
    '<p>전체 경로에서 첫 도입 판 변경</p>'+(warnings.join('　')||'없음');
}
function editor(){
  const l=focus, group=main.filter(x=>x.chapter===l.chapter),i=group.indexOf(l);
  const board=l.draft?'<p>가상 판 · 설계 가정만 표시</p>':'<div class="board" style="grid-template-columns:repeat('+l.rows[0].length+',1fr)">'+l.rows.map((s,y)=>[...s].map((c,x)=>{
    const layer=k=>l[k]?.[y]?.[x]??'.';
    const text=(layer('orig')==='o'?'◇':'')+(c==='.'?'':c)+(layer('mix')!=='.'?'/'+layer('mix'):'')+(layer('under')!=='.'?'›'+layer('under'):'');
    return '<span class="'+esc(c.toUpperCase())+'">'+esc(text)+'</span>';
  }).join('')).join('')+'</div>';
  $('editor').innerHTML='<small>'+esc(l.region)+'　/　'+esc(l.id)+'</small><h2>'+esc(l.number+'　'+nameOf(l))+'</h2>'+
    '<div class="fields"><div>'+board+'</div><div><b>기준 '+esc(ref.get(l.id)?.label??'신규')+' → '+esc(l.number)+'</b><p>최소 '+l.par+'수 · '+l.bits+'비트<br>예상 '+estimate(l,plan)+'초 / 실측 '+(actual(l)??'—')+'초</p>'+
    (l.draft?'': '<p>안전한 첫 수 '+l.safe+' / '+l.total+'<br>최단 풀이 '+l.ways+'가지</p>')+l.tags.map(t=>'<span class="tag">'+esc(t)+'</span>').join('')+'</div></div>'+
    '<p>원본 배열 · 소문자 겹　/ 반반　› 밑색　◇ 보호　# 장애물</p>'+
    '<div class="fields"><label>역할 <select id="role">'+options(roles.map(t=>[t,t]),l.role)+'</select></label><label>예상 초 <input id="seconds" type="number" min="1" max="86400" placeholder="자동" value="'+(l.seconds??'')+'"></label></div>'+
    '<label>설계 의도<input id="intent" type="text" value="'+esc(l.intent)+'"></label><div class="line"><button id="apply">판 정보 반영</button>'+
    (l.extra?'해금 조건 '+pickButton(ordered.find(x=>x.id===l.parent)):'<label>지역 안에서 <select id="position">'+options(group.map((x,j)=>[j,(j+1)+'번째']),i)+'</select> <button id="move">이동</button></label>')+'</div>'+
    (l.draft?'<button id="remove">가상 판 삭제</button>':'')+
    '<details id="addPanel"><summary>선택한 판 뒤에 새 판 가정하기</summary><form id="newform"><input type="text" id="newname" required maxlength="50" placeholder="새 판 이름">'+
    '<div class="fields"><label>종류 <select id="kind"><option '+(l.extra?'disabled':'')+'>메인</option><option '+(l.extra?'selected':'')+'>Extra</option></select></label><label>역할 <select id="newrole">'+options(roles.map(t=>[t,t]),'휴식')+'</select></label>'+
    '<label>최소 수 <input type="number" min="1" max="100" required value="3" id="newpar"></label><label>부담 비트 <input type="number" min="0" max="100" step="0.01" required value="2" id="newbits"></label></div>'+
    tags.map(t=>'<label><input type="checkbox" name="tags" value="'+t+'">'+t+'　</label>').join('')+
    '<p>Extra는 선택한 판을 해금 조건으로 사용합니다. 새 판은 가정값이며 퍼즐 파일을 생성하지 않습니다.</p><button class="gold">비교안에 추가</button></form></details>';
  $('apply').onclick=()=>{
    if(!$('seconds').reportValidity())return;
    const next=structuredClone(plan),item=next.levels.find(x=>x.id===l.id);
    item.role=$('role').value;item.intent=$('intent').value;item.seconds=$('seconds').valueAsNumber||null;
    commit(next,l.id,'판 정보 반영 완료');
  };
  if(!l.extra)$('move').onclick=()=>{
    const target=group[+$('position').value];
    if(target.id===l.id)return;
    const a=plan.levels.slice(),j=a.findIndex(x=>x.id===target.id);
    const [item]=a.splice(a.findIndex(x=>x.id===l.id),1);
    a.splice(j,0,item);commit({...plan,levels:a},l.id,'지역 안에서 이동했습니다.');
  };
  if(l.draft)$('remove').onclick=()=>{
    if(ordered.some(x=>x.parent===l.id))return message('연결된 Extra를 먼저 삭제하세요.');
    const a=plan.levels.filter(x=>x.id!==l.id);
    commit({...plan,levels:a},l.parent??group[Math.max(0,i-1)].id,'가상 판 삭제 완료');
  };
  $('newform').onsubmit=e=>{
    e.preventDefault();
    const extra=$('kind').value==='Extra', id='draft-'+Date.now();
    const item={id,extra,draft:true,name:$('newname').value,chapter:l.chapter,region:l.region,
      role:extra?'보너스':$('newrole').value,intent:'',tags:new FormData(e.target).getAll('tags'),
      par:+$('newpar').value,bits:+$('newbits').value,label:'',parent:extra?l.id:undefined};
    const a=plan.levels.slice();
    if(extra){
      let n=1;while(a.some(x=>x.label==='신규 E'+n))n++;
      item.label='신규 E'+n;a.push(item);
    }else a.splice(a.findIndex(x=>x.id===l.id)+1,0,item);
    commit({...plan,levels:a},id,'가상 판 추가 완료');
  };
}
function table(){
  const list=ordered.filter(l=>(!$('chapter').value||l.chapter===$('chapter').value)&&
    [true,!l.extra,l.extra,changed(l),!l.extra&&hardJump(main,main.indexOf(l))][$('show').selectedIndex]);
  $('rows').innerHTML=list.map(l=>{
    const count=times.get(l.id+'|'+signature(l))?.length??0;
    const cells=[ref.get(l.id)?.label??'신규',nameOf(l)+(l.extra?' ← '+ordered.find(x=>x.id===l.parent).number:''),l.role,l.tags.join(' · ')||'기본',l.par,
      l.draft?'—':l.safe+' / '+l.total,l.tools??'—',l.hidden??'—',l.bits,estimate(l,plan),count?actual(l)+' ('+count+')':'—'];
    return '<tr class="'+(l.id===selected?'active':'')+'"><td>'+pickButton(l)+(changed(l)?' <em>◆</em>':'')+'</td>'+cells.map(x=>'<td>'+esc(x)+'</td>').join('')+'</tr>';
  }).join('');
}
function render(){
  ordered=order(plan.levels);main=mains(ordered);
  focus=ordered.find(l=>l.id===selected)??main[0];selected=focus.id;
  const c=$('chapter');
  c.innerHTML=options([['','전 지역'],...new Map(main.map(l=>[l.chapter,l.number.split('-')[0]+' · '+l.region]))],c.value);
  const include=l=>!c.value||l.chapter===c.value;
  view=main.filter(include);before=mains(base).filter(include);
  const trial=FLOW_DATA.trials[c.value];
  const route=list=>list.map(l=>esc(l.label||'신규')).join(' → ');
  $('trial').innerHTML=trial?
    '기준 번호 순서　'+route(before)+'　/　<b>'+route(view)+'</b><br>지역 내 최대 상승폭　'+Flow.peakRise(before)+' → <b>'+Flow.peakRise(view)+'비트</b>　·　'+
    (c.value==='coat'?'휴식 판을 앞당기면 마지막 두 판이 연달아 부담스럽지 않은지 살펴보세요.':'밑장과 팔레트를 먼저 접한 뒤, 타격으로 시작하는 방법을 스스로 찾는지 살펴보세요.'):
    '67-v1에서 시작합니다. 한 지역씩 선택하면 원안과 변경안의 진행 순서와 가장 큰 상승폭을 비교할 수 있습니다.';
  $('per').value=plan.per;$('cost').value=plan.cost;
  $('prev').disabled=view.indexOf(focus)<=0;$('next').disabled=!view.includes(focus)||view.indexOf(focus)===view.length-1;
  $('undo').disabled=!historyStack.length;
  $('loginfo').textContent=(logTrial?logTrial+' · ':'')+fileCount+'개 파일 · 일치하는 판 '+ordered.filter(l=>actual(l)!=null).length+'개. 기록은 이 창에서만 사용하며 저장 파일에 넣지 않습니다.';
  summary();plot();spacing();editor();table();
}
function saveFile(name,content,type){
  const a=document.createElement('a');
  a.href=URL.createObjectURL(new Blob([content],{type}));a.download=name;a.click();
  setTimeout(()=>URL.revokeObjectURL(a.href),2000);
}
$('tag').innerHTML=options(tags.map(t=>[t,t]),'돌');
$('tag').onchange=spacing;$('metric').onchange=plot;$('show').onchange=table;
$('chapter').onchange=()=>{
  if($('chapter').value)selected=main.find(l=>l.chapter===$('chapter').value).id;
  render();
};
$('prev').onclick=()=>selectLevel(view[view.indexOf(focus)-1].id);
$('next').onclick=()=>selectLevel(view[view.indexOf(focus)+1].id);
for(const k of ['per','cost'])$(k).onchange=()=>{
  if(!$(k).value||!$(k).reportValidity()){$(k).value=plan[k];return}
  commit({...plan,[k]:+$(k).value},selected,'시간 가정을 변경했습니다.');
};
$('undo').onclick=()=>{
  const prev=historyStack.pop();
  plan=prev.plan;selected=prev.selected;
  $('chapter').value=prev.chapter;render();message('이전 비교안으로 돌아왔습니다.');
};
$('reset').onclick=()=>commit(blank(),'p-09','기준 복원 완료',true);
$('current').onclick=()=>commit(blank(FLOW_DATA.current??base),'p-09',FLOW_DATA.current?'빌드된 작업본을 열었습니다.':'마지막 빌드의 작업본과 기준본이 같습니다.',true);
function compareTrial(chapter){
  const p=blank();
  const pairs=chapter?[FLOW_DATA.trials[chapter]]:Object.values(FLOW_DATA.trials);
  for(const pair of pairs)Flow.swapPair(p.levels,pair);
  commit(p,pairs[0][1],'기준에서 '+pairs.map(pair=>pair.map(id=>ref.get(id).label).join(' ↔ ')).join(', ')+' 순서를 바꿨습니다.',false,chapter);
}
for(const button of document.querySelectorAll('[data-trial]'))button.onclick=()=>compareTrial(button.dataset.trial);
$('example').onclick=()=>compareTrial('');
$('save').onclick=()=>saveFile('flow-67-v1-'+Date.now()+'.json',JSON.stringify(plan,null,2),'application/json');
$('load').onclick=()=>$('openFile').click();
$('openFile').onchange=async e=>{
  const file=e.target.files[0];if(!file)return;e.target.value='';
  try{
    const p=validate(JSON.parse(await file.text()));
    commit(p,p.levels[0].id,'비교안을 열었습니다.',true);
  }catch{message('읽을 수 없는 비교안입니다. 67-v1 저장 파일을 확인하세요.')}
};
$('logbtn').onclick=()=>$('logs').click();
$('logs').onchange=async e=>{
  const files=Array.from(e.target.files);if(!files.length)return;e.target.value='';
  const groups=new Map();
  const trials=new Set();
  try{
    const levels=plan.levels;
    for(const file of files){
      const text=await file.text();
      const first=text.trim().split(/\r?\n/,1)[0];
      trials.add(first?JSON.parse(first).trial??'':'');
      if(trials.size>1)return message('실험별로 파일을 나눠 열어 주세요. 이전 집계를 유지합니다.');
      for(const [id,sec] of samples(text,levels)){
        const key=id+'|'+signature(levels.find(l=>l.id===id));
        if(!groups.has(key))groups.set(key,[]);
        groups.get(key).push(sec);
      }
    }
    logTrial=[...trials][0];times=groups;fileCount=files.length;render();message('기록 집계 완료');
  }catch{message('JSONL 파일을 확인하세요. 이전 집계가 유지됩니다.')}
};
$('clearlogs').onclick=()=>{times.clear();fileCount=0;logTrial='';render();message('기록 집계 초기화 완료')};
$('csv').onclick=()=>{
  const quote=s=>'"'+(/^[=+@\-\t\r]/.test(s)?"'":'')+s.replaceAll('"','""')+'"';
  const content=Array.from(document.querySelectorAll('tr'),r=>Array.from(r.cells,c=>quote(c.textContent.replace(/ ◆$/,'').trim())).join(',')).join('\r\n');
  saveFile('flow-table.csv','\ufeff'+content,'text/csv;charset=utf-8');
};
document.addEventListener('click',e=>{
  const el=e.target.closest('[data-pick]');if(!el)return;
  const fromTable=el.closest('table');selectLevel(el.dataset.pick);
  if(fromTable)$('editor').scrollIntoView({block:'nearest'});
});
$('chart').onkeydown=e=>{
  if(['Enter',' '].includes(e.key)&&e.target.dataset.pick){
    e.preventDefault();selectLevel(e.target.dataset.pick);
  }
};
window.addEventListener('resize',plot);
render();message('기준본과 동일 · 원본 보호');
const initial=location.hash.slice(1);
if(Object.hasOwn(FLOW_DATA.trials,initial))compareTrial(initial);
