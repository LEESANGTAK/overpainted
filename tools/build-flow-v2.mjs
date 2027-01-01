// Compile the alternate campaign from the frozen boards. Never overwrite v1.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {parseLevel} from '../core/rules.js';
import {analyze} from '../core/solver.js';

const file = name => new URL('../'+name,import.meta.url);
const baseline = JSON.parse(readFileSync(file('levels/flow/67-v1.json')));
const byId = new Map(baseline.levels.map(l=>[l.id,l]));
const levels = [];
function add(id,name,ko,rows,props={}) {
  assert(!byId.has(id));
  const board = {id,name,ko:{name:ko},rows:rows.split('/'),...props};
  const result = analyze(parseLevel(board));
  assert(result.solvable,id);
  for (const tool of ['palette','tape']) {
    if (props[tool]) assert(!analyze(parseLevel({...board,[tool]:0})).solvable,id);
  }
  byId.set(id,{...board,par:result.minStrikes});
  console.log(id,result.minStrikes,result.startSafe+'/'+result.startMoves,result.trapBits.toFixed(2));
}
add('v-open','Open the Way','길 열기','A.B/..A/..B');
// A fixed stone must protect a needed match, even if the player tries another route.
function stone(id,name,ko,rows) {
  add(id,name,ko,rows);
  const open = rows.replaceAll('#','.').split('/');
  assert(!analyze(parseLevel({rows:open})).solvable,id+' can ignore the stone');
}
stone('v-screen','Screen','가림돌','AA../A.#A/....');
stone('v-gap','Through the Gap','틈 사이','..AA/A#BA/..../C.BC');
add('v-beat','One Beat Late','한 박자 늦게','..BB/..B./AB.A/..AA');
stone('v-hold','While the Stone Holds','돌이 막는 동안','..B./..AB/B#.A/..BB');
add('v-echo','Echo','메아리','.../a.a/...');
add('v-keep','Save the Last Coat','한 겹은 나중에','..AA/AB.A/...b/..B.');
add('v-return','Back Again','돌아온 자리','B.../AB.A/.AaA/....');
add('v-corner','Around the Corner','모퉁이','a.A/.../B..',{under:['B..','...','...']});
add('v-link','Common Ground','두 색의 다리','A.B/.A./...',{mix:['...','.B.','...']});
add('v-kiln','First Firing','첫 불','.../.A./BA.',{palette:1});
add('v-cover','In the Shade','그늘 아래','BA.B/AA../....',{tape:1,palette:1});
add('v-weave','Weave','엮기','.AA./...a/A.B.',{mix:['.B..','....','....']});
add('v-shelter','Shelter','작은 쉼터','BA.A/..a./BB.B',{
  orig:['.o..','....','....'],under:['....','..B.','....']
});
add('v-passage','Narrow Passage','좁은 통로','.AAA/..../BB..',{tape:1,palette:1});

// The game shows a board as a diamond, its first cell at the top. These boards could be cleared by simply reading
// down that diamond (docs/flow-v2.md), so they are turned: the first sight at the top is a trap, and the right
// first strike lies low, left or right by turns. The puzzle itself is unchanged. The frozen boards stay as drawn.
const turned = {
  'p-order':'r180','p-reach':'anti','v-screen':'flipH','p-apart':'r180','p-08':'r270',
  'p-mix1':'flipH','p-mix4':'r270','p-mix5':'r180','p-mixbelow':'r270'
};
const flip = rows => rows.map(r=>[...r].reverse().join(''));
const turns = {
  flipH: flip,
  r180: rows => flip([...rows].reverse()),
  r270: rows => [...rows[0]].map((_,x)=>rows.map(r=>r[x]).join('')).reverse(),
  anti: rows => flip(turns.r270(rows))
};
function turn(level) {
  const how = turns[turned[level.id]];
  if (!how) return level;
  const next = {...level};
  for (const key of ['rows','under','mix','orig']) if (next[key]) next[key] = how(next[key]);
  assert.equal(analyze(parseLevel(next)).minStrikes,level.par,level.id);
  return next;
}

// IDs following a slash form an optional chain rooted at the preceding main.
const route = {
  solvent:'t-row t-col p-02 p-alone v-open t-six p-03 t-third p-pair p-06',
  shield:'p-order p-reach v-screen v-gap v-beat v-hold p-apart/p-08',
  coat:'v-echo p-twice p-thin v-keep v-return p-count/p-09/p-10',
  under:'v-corner p-onemore p-turn p-peel p-toosoon',
  mix:'v-link p-mix1 p-mix4 p-mix3 p-mix5 p-mixbelow',
  palette:'v-kiln p-palette1 p-palette2 p-scraped/p-halfcol p-palette3 p-palette4',
  tape:'p-mask p-after p-inplace/p-waitcoat p-behindtape v-cover p-mixmask',
  orig:'p-orig1 p-orig3 p-orig2 p-twoover p-orig4 p-orig5',
  together:'v-weave p-sameside p-guard p-chain/p-11/p-12 p-third p-hiding p-beside p-redshare/p-allways',
  attic2:'v-shelter p-dustsheet p-twodown p-foldedcorner p-athand p-lasttube v-passage p-maskedtwice'
};
// Main boards a chapter has over the baseline (2027-01-01). Its constellation needs a star for each (region_art.gd).
const more = {shield:2,coat:2};
for (const {id:chapter} of baseline.chapters) {
  const mains = route[chapter].split(' ');
  assert.equal(mains.length,baseline.levels.filter(l=>l.chapter===chapter&&!l.extra).length+(more[chapter]??0));
  for (const path of mains) {
    let parent;
    for (const id of path.split('/')) {
      const l = byId.get(id);
      assert(l && (!l.chapter || l.chapter===chapter),id);
      assert(!levels.some(d=>d.id===id),id);
      const next = {...turn(l),chapter};
      if (parent) Object.assign(next,{extra:true,parent});
      else assert(!l.extra);
      levels.push(next);
      parent = id;
    }
  }
}
const output = file('godot/data/flow-v2.json');
// The demo build, and the playtest site with it: chapters 1-3 (2027-01-01; the frozen baseline says 1-5).
const demo = ['solvent','shield','coat'];
const data = {...baseline,source:'tools/build-flow-v2.mjs + levels/flow/67-v1.json',demo,levels};
if (process.argv.includes('--check')) assert.deepEqual(JSON.parse(readFileSync(output)),data);
else writeFileSync(output,JSON.stringify(data,null,2)+'\n');
console.log(levels.length,'levels. Retired:',baseline.levels.filter(l=>!levels.some(d=>d.id===l.id)).map(l=>l.id));
