const fs=require('fs');const mk=()=>{const m=new Map();return{getItem:k=>m.has(k)?m.get(k):null,setItem:(k,v)=>m.set(k,String(v)),removeItem:k=>m.delete(k)}};
global.localStorage=mk();global.sessionStorage=mk();
const store={};const subs=[];const colOf=n=>store[n]??=new Map();
const dbFor=()=>({collection:n=>{const mkq=q=>({orderBy:(f,d)=>mkq({...q,ord:[f,d]}),limit:l=>mkq({...q,lim:l}),
 doc:id=>({set:async d=>{await 0;colOf(n).set(id,JSON.parse(JSON.stringify(d)));subs.filter(s=>s.n===n).forEach(s=>s.fire())},delete:async()=>{await 0;colOf(n).delete(id);subs.filter(s=>s.n===n).forEach(s=>s.fire())}}),
 onSnapshot(next){let prev=new Map();const s={n,fire:()=>{let docs=[...colOf(n)].map(([id,d])=>({id,data:()=>d}));if(q.ord){const [f,dir]=q.ord;docs.sort((a,b)=>(a.data()[f]>b.data()[f]?1:-1)*(dir==='desc'?-1:1))}
  const cur=new Map(docs.map(d=>[d.id,JSON.stringify(d.data())]));const ch=[];docs.forEach(d=>{if(!prev.has(d.id))ch.push({type:'added',doc:d});else if(prev.get(d.id)!==cur.get(d.id))ch.push({type:'modified',doc:d})});
  prev.forEach((v,id)=>{if(!cur.has(id))ch.push({type:'removed',doc:{id,data:()=>JSON.parse(v)}})});prev=cur;next({docs,size:docs.length,empty:!docs.length,docChanges:()=>ch,metadata:{fromCache:false}})}};subs.push(s);setTimeout(s.fire,0);return()=>{}}});return mkq({})}});
const CL=()=>({use:async n=>n==='db'?dbFor():null});
eval(fs.readFileSync('engine_live.js','utf8')+';global.MLC=makeLiveClient');
(async()=>{const ok=(c,m)=>{if(!c){console.log('FAIL',m);process.exitCode=1}else console.log('ok',m)};
 const EM=u=>u+'@users.gramchat.app';const W=()=>new Promise(r=>setTimeout(r,60));
 const X=await MLC(CL());await W();
 await X.auth.signUp({email:EM('wawan'),password:'rahasia1',options:{data:{username:'wawan'}}});const R=(await X.from('profiles').select('*').eq('username','wawan').single()).data;
 let ev=[];X.channel('t').on('postgres_changes',{event:'UPDATE',schema:'public',table:'profiles'},p=>ev.push(p.new)).subscribe();
 // perangkat lain: dokumen badges tiba SETELAH profil (urutan snapshot bisa terbalik)
 store['badges'].set(R.id,{row:{user_id:R.id,color:'purple',set_by:'adm-owneraliyaz-id',set_at:new Date().toISOString()},ts:''});
 subs.filter(x=>x.n==='badges').forEach(x=>x.fire());await W();
 ok(ev.some(e=>e.id===R.id&&e.badge==='purple'),'dokumen badges yang datang belakangan memicu pembaruan profil (centang muncul)');
 store['badges'].delete(R.id);subs.filter(x=>x.n==='badges').forEach(x=>x.fire());await W();
 ok(ev.some(e=>e.id===R.id&&!e.badge),'dokumen badges dihapus memicu pembaruan (centang hilang)');
 process.exit()})();