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
 await X.auth.signUp({email:EM('toni'),password:'rahasia1',options:{data:{username:'toni'}}});const T=(await X.from('profiles').select('*').eq('username','toni').single()).data;
 // keadaan lama: centang merah tersimpan di baris profil, tanpa tabel badges
 const doc=store['profiles'].get(T.id);doc.row.badge='red';doc.row.verified=true;subs.filter(x=>x.n==='profiles').forEach(x=>x.fire());await W();
 await X.auth.signInWithPassword({email:EM('owneraliyaz.id'),password:'admin123'});
 const get=async()=>(await X.from('profiles').select('*').eq('id',T.id).single()).data;
 ok((await get()).badge==='red','keadaan awal merah (data lama)');
 let r=await X.rpc('set_badge',{uid:T.id,color:'blue'});ok(!r.error&&(await get()).badge==='blue','ganti merah -> biru');
 r=await X.rpc('set_badge',{uid:T.id,color:'red'});ok(!r.error&&(await get()).badge==='red','ganti biru -> merah');
 r=await X.rpc('set_badge',{uid:T.id,color:null});let g=await get();ok(!r.error&&!g.badge&&!g.verified,'cabut');
 r=await X.rpc('set_badge',{uid:T.id,color:''});ok(!r.error,'cabut dengan string kosong');
 r=await X.rpc('set_badge',{uid:T.id,color:'yellow'});ok(!r.error&&(await get()).badge==='yellow','pasang lagi kuning');
 // jalur seperti aplikasi: update profil oleh pemilik akun tidak mengubah centang
 await X.auth.signInWithPassword({email:EM('toni'),password:'rahasia1'});await X.from('profiles').update({bio:'hai',badge:'red',verified:true}).eq('id',T.id);await W();ok((await get()).badge==='yellow','pengguna tak bisa mengubah centangnya sendiri');
 process.exit()})();