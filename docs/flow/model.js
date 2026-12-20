// Pure comparisons, shared by the offline page and the regression checks.
const Flow = (() => {
  const roles=['학습','확인','응용','반전','도전','휴식','절정','보너스','미분류'];
  const tags=['3색 이상','겹','밑장','반반','팔레트','돌','보호'];
  const mains=levels=>levels.filter(l=>!l.extra);
  function order(levels){
    const result=[], numbers=new Map();
    function add(l,label){
      result.push({...l,number:label});
      for(const child of levels.filter(x=>x.extra&&x.parent===l.id)) add(child,child.label);
    }
    for(const l of mains(levels)){
      if(!numbers.has(l.chapter)) numbers.set(l.chapter,{region:numbers.size+1,n:0});
      const group=numbers.get(l.chapter);
      add(l,group.region+'-'+(++group.n));
    }
    return result;
  }
  const hardJump=(a,i)=>i>0 && a[i].bits-a[i-1].bits>=3;
  const forced=l=>l.total>1&&l.safe===1;
  function swapPair(levels,[a,b]){
    const i=levels.findIndex(l=>l.id===a),j=levels.findIndex(l=>l.id===b);
    if(i<0||j<0||levels[i].chapter!==levels[j].chapter) throw Error('비교할 판을 확인하세요.');
    [levels[i],levels[j]]=[levels[j],levels[i]];
  }
  function peakRise(list){
    return Math.max(0,...list.slice(1).map((l,i)=>l.bits-list[i].bits)).toFixed(2);
  }
  function longest(list){
    let max=0,run=0;
    for(const l of list){run=forced(l)?run+1:0;max=Math.max(max,run)}
    return max;
  }
  function estimate(l,plan){return l.seconds??Math.round(l.par*plan.per+l.bits*plan.cost)}
  function signature(l){
    return JSON.stringify(['rows','mix','under','orig','palette','tape'].map(k=>l[k]??null));
  }
  function samples(text,levels){
    // One first successful visit per board per file. Restarts are part of that visit.
    const valid=new Map(levels.filter(l=>!l.draft).map(l=>[l.id,signature(l)]));
    const values=new Map();
    let active=null;
    for(const line of text.split(/\r?\n/)){
      if(!line.trim()) continue;
      const e=JSON.parse(line);
      if(!Number.isFinite(e.t)) continue;
      if(e.type==='level_start'){
        active=valid.get(e.lvl)===signature(e)&&!e.dev?{id:e.lvl,start:e.t,off:0}:null;
      }else if(['session_start','session_end','leave'].includes(e.type)) active=null;
      else if(active){
        if(e.type==='away') active.away??=e.t;
        if(e.type==='back'&&active.away!=null){
          active.off+=e.t-active.away;
          delete active.away;
        }
        if(e.type==='win'&&e.lvl===active.id){
          const ms=e.t-active.start-active.off;
          if(ms>0&&!values.has(e.lvl)&&active.away==null) values.set(e.lvl,ms/1000);
          active=null;
        }
      }
    }
    return values;
  }
  function median(values){
    if(!values?.length) return null;
    const a=[...values].sort((x,y)=>x-y), i=Math.floor(a.length/2);
    return Math.round((a[i]+a[a.length-1-i])*5)/10;
  }
  function validate(plan){
    const fail=()=>{throw Error('비교안 형식과 67-v1 기준을 확인하세요.')};
    const num=(n,min,max)=>Number.isFinite(n)&&n>=min&&n<=max;
    if(!plan||plan.version!=='67-v1'||!Array.isArray(plan.levels)||!num(plan.per,1,600)||!num(plan.cost,0,600)) fail();
    const a=plan.levels;
    if(!mains(a).length||a.length>500||new Set(a.map(l=>l.id)).size!==a.length) fail();
    const seen=new Set();
    let prev;
    for(const l of a){
      if(![l.id,l.chapter,l.region,l.intent,l.label,l.ko?.name??l.name].every(s=>typeof s==='string')||
        !roles.includes(l.role)||!Array.isArray(l.tags)||l.tags.some(t=>!tags.includes(t))||
        !num(l.bits,0,1000)||!num(l.par,1,1000)||l.seconds!=null&&!num(l.seconds,1,86400)) fail();
      if(!l.draft&&(!Array.isArray(l.rows)||!l.rows.length||l.rows.some(r=>typeof r!=='string'||!r.length)||
          ![l.safe,l.total,l.hidden,l.tools,l.ways].every(Number.isSafeInteger))) fail();
      if(l.draft&&['safe','total','hidden','tools','ways','rows'].some(k=>k in l))fail();
      if(l.extra){
        let p=l;
        for(let i=0;p.extra;i++){
          p=a.find(x=>x.id===p.parent);
          if(!p||i>=a.length||p.chapter!==l.chapter) fail();
        }
      }else if(prev!==l.chapter){
        if(seen.has(l.chapter)) fail();
        seen.add(l.chapter);prev=l.chapter;
      }
    }
    return plan;
  }
  return {roles,tags,mains,order,hardJump,forced,longest,estimate,signature,samples,median,validate,swapPair,peakRise};
})();
