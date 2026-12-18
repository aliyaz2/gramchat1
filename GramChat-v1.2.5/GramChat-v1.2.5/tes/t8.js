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
 await X.auth.signUp({email:EM('rani'),password:'rahasia1',options:{data:{username:'rani'}}});const R=(await X.from('profiles').select('*').eq('username','rani').single()).data;
 let ev=[];X.channel('t').on('postgres_changes',{event:'UPDATE',schema:'public',table:'profiles'},p=>ev.push(p.new)).subscribe();
 await X.auth.signInWithPassword({email:EM('owneraliyaz.id'),password:'admin123'});
 let r=await X.rpc('set_badge',{uid:R.id,color:'green'});await W();
 ok(!r.error,'owner memberi centang hijau');
 ok(ev.some(e=>e.id===R.id&&e.badge==='green'&&e.verified),'event realtime membawa warna centang');
 // simulasi perangkat penerima yang datanya basi menimpa dokumen profil (tanpa centang)
 const doc=store['profiles'].get(R.id);const stale=JSON.parse(JSON.stringify(doc));stale.row.badge=null;stale.row.verified=false;stale.row.last_seen='2030-01-01T00:00:00.000Z';
 store['profiles'].set(R.id,stale);subs.filter(x=>x.n==='profiles').forEach(x=>x.fire());await W();
 let p=(await X.from('profiles').select('*').eq('id',R.id).single()).data;
 ok(p.badge==='green'&&p.verified,'centang TIDAK hilang walau dokumen profil ditimpa data basi');
 ev=[];store['profiles'].set(R.id,{...stale,row:{...stale.row,bio:'x'}});subs.filter(x=>x.n==='profiles').forEach(x=>x.fire());await W();
 ok(ev.every(e=>e.id!==R.id||e.badge==='green'),'event dari perangkat lain tetap membawa centang');
 await X.auth.signInWithPassword({email:EM('rani'),password:'rahasia1'});
 p=(await X.from('profiles').select('*').eq('id',R.id).single()).data;ok(p.badge==='green','penerima melihat centang di profilnya sendiri');
 await X.auth.signInWithPassword({email:EM('owneraliyaz.id'),password:'admin123'});
 await X.rpc('set_badge',{uid:R.id,color:null});await W();p=(await X.from('profiles').select('*').eq('id',R.id).single()).data;ok(!p.badge&&!p.verified,'cabut centang');
 let g=(await X.from('profiles').select('*').eq('username','gramchat.id').single()).data;ok(g.badge==='red','gramchat.id tetap merah');
 await X.rpc('set_badge',{uid:g.id,color:'blue'});await W();g=(await X.from('profiles').select('*').eq('username','gramchat.id').single()).data;ok(g.badge==='blue','owner bisa ganti warna akun resmi');
 await X.rpc('set_badge',{uid:g.id,color:'red'});
 process.exit()})();