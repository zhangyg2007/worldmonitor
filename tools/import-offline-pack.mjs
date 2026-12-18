// 录入: tools/worldmonitor-offline-pack.json → WM 新闻 digest 存储层
// 写入键(与 server 代码一致):
//   news:digest:v1:full:en             = ListFeedDigestResponse (canonical, TTL 900s)
//   news:digest:lastgood:v1:full:en    = AcceptedSnapshot {acceptedAt,categoryCount,itemCount,data}
import {readFileSync,existsSync} from 'node:fs';
import {execFileSync} from 'node:child_process';

const PACK='/data/projects/worldmonitor/tools/worldmonitor-offline-pack.json';
const ENV='/data/projects/worldmonitor/.env';

function envVal(file,k){
  const line=readFileSync(file,'utf8').split('\n').find(l=>l.startsWith(k+'='));
  if(!line) return null;
  return line.slice(k.length+1).trim().replace(/^"(.*)"$/,'$1');
}

// ---- 1. 读取 pack 的 100 条 DW 新闻 ----
const pack=JSON.parse(readFileSync(PACK,'utf8'));
const src=pack.feeds.captured[0];
const items=src.items;
if(!Array.isArray(items)||items.length<10) throw new Error('pack 里新闻不足');
console.log('读取',src.name,'新闻',items.length,'条');

// ---- 2. 关键词分类(按 WM CategoryBucket 风格) ----
const CAT_RULES=[
 ['markets', /\b(stocks|shares|economy|economic|tariff|tariffs|trade|inflation|recession|gdp|central bank|rate cut|market|markets|fiscal|deficit|budget|investor)\b/i],
 ['geopolitics', /\b(war|nato|attack|missile|strike|missles|sanctions|sanction|ukraine|russia|china|iran|israel|gaza|libya|syria|korea|nuclear|alliance|tension|tensions|invasion|troops|defense|defence)\b/i],
 ['policy', /\b(eu|european|brussels|congress|senate|white house|parliament|minister|government|governments|regulation|court|courts|verdict|pope|vatican|election|vote|policy|migrant|refugees)\b/i],
 ['science', /\b(scientists|science|space|station|nasa|discovery|discover|quasar|climate|energy|tech|technology|robot|ai|artificial)\b/i],
];
function categorize(title,desc){
  const t=title+' '+desc;
  for(const [c,re] of CAT_RULES) if(re.test(t)) return c;
  return 'general';
}

// ---- 3. 映射为 WM NewsItem ----
const now=Date.now();
const buckets={};
const feedStatuses={};
feedStatuses[src.name]='captured-offline:'+items.length;
let droppedFreshness=0;
for(const it of items){
  const pubMs=Date.parse(it.pubDate);
  if(!Number.isFinite(pubMs)|| now-pubMs>7*86400000){droppedFreshness++;continue;}
  const cat=categorize(it.title,it.desc||'');
  buckets[cat]=buckets[cat]||{items:[]};
  buckets[cat].items.push({
    source: it.source||src.name,
    title: it.title,
    link: it.link,
    publishedAt: pubMs,
    isAlert:false,
    locationName:'',
    importanceScore:50,
    corroborationCount:1,
    snippet:(it.desc||'').slice(0,400),
    tickers:[],
    credibilityScore:80,
  });
}
const totalCount=Object.values(buckets).reduce((n,b)=>n+b.items.length,0);
console.log('分类桶:',Object.fromEntries(Object.entries(buckets).map(([k,v])=>[k,v.items.length])),'丢弃过期',droppedFreshness);

const response={
  categories:buckets,
  feedStatuses,
  generatedAt:new Date().toISOString(),
  coverage:{
    state:'partial', attemptedAt:new Date().toISOString(),
    itemsServed:totalCount, publisherCount:1,
    feedTotal:1, feedCompleted:1,
    categoryTotal:Object.keys(buckets).length, categoryCompleted:Object.keys(buckets).length,
    categoryStates:Object.fromEntries(Object.entries(buckets).map(([k])=>[k,'captured-offline'])),
    droppedFeedCap:0, droppedUndated:0, droppedFreshness, droppedCategoryCap:0,
    servedStale:false, staleAgeSeconds:0, staleReason:'',
  },
};
const digestJson=JSON.stringify(response);

// ---- 4. lastgood snapshot ----
const snapshot={acceptedAt:now,categoryCount:Object.keys(buckets).length,itemCount:totalCount,data:response};
const snapshotJson=JSON.stringify(snapshot);

// ---- 5. 写 redis (docker exec + stdin, 避免 shell 注入) ----
const P=envVal(ENV,'REDIS_PASSWORD');
if(!P) throw new Error('REDIS_PASSWORD 缺失');
function execRedis(args){
  // 通过宿主机 docker 进 redis 容器执行；value 经 argv 传入避免引号问题
  return execFileSync('docker',['exec','-i','worldmonitor-redis','redis-cli','-a',P,'--no-auth-warning',...args],{encoding:'utf8',maxBuffer:64*1024*1024});
}
execRedis(['SET','news:digest:v1:full:en',digestJson,'EX','900']);
execRedis(['SET','news:digest:lastgood:v1:full:en',snapshotJson,'EX','21600']);
console.log('SET 完成, 核验:');
const ttlDigest=execRedis(['TTL','news:digest:v1:full:en']).trim();
const ttlLast=execRedis(['TTL','news:digest:lastgood:v1:full:en']).trim();
console.log('  news:digest:v1:full:en        ttl=',ttlDigest,'s  size=',digestJson.length);
console.log('  news:digest:lastgood:v1:full:en ttl=',ttlLast,'s  size=',snapshotJson.length);

// ---- 6. 读回校验 ----
const back=execRedis(['GET','news:digest:v1:full:en']);
const parsed=JSON.parse(back);
const roundTrip=Object.values(parsed.categories).reduce((n,b)=>n+b.items.length,0);
console.log('读回校验: categories=',Object.keys(parsed.categories).length,'items=',roundTrip,'(期望',totalCount+')  ',roundTrip===totalCount?'✅ 一致':'❌ 不一致');
