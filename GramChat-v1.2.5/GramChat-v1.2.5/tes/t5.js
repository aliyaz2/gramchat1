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
 const EM=u=>u+'@users.gramchat.app';const W=()=>new Promise(r=>setTimeout(r,40));
 const X=await MLC(CL());await W();
 let r=await X.auth.signInWithPassword({email:EM('gramchat.id'),password:'admin123'});ok(r.data.session,'GramChat.id login admin123');
 let g=(await X.from('profiles').select('*').eq('username','gramchat.id').single()).data;ok(g.user_code==='GRAMCHAT'&&g.badge==='red'&&g.verified,'gramchat.id: ID GRAMCHAT + centang merah');
 r=await X.auth.signInWithPassword({email:EM('owneraliyaz.id'),password:'admin123'});ok(r.data.session,'OwnerAliyaz.id login admin123');
 let o=(await X.from('profiles').select('*').eq('username','owneraliyaz.id').single()).data;ok(o.user_code==='ALIYAZGRP'&&o.badge==='red','OwnerAliyaz.id: ID ALIYAZGRP + centang merah');
 for(const n of ['gramchat.id','owneraliyaz.id','aliyazgochat.id']){r=await X.auth.signUp({email:EM(n),password:'hack123',options:{data:{username:n}}});ok(r.error,'nama '+n+' tidak bisa didaftarkan')}
 r=await X.auth.signUp({email:EM('ani'),password:'rahasia1',options:{data:{username:'ani'}}});const ani=(await X.from('profiles').select('*').eq('username','ani').single()).data;
 r=await X.rpc('set_badge',{uid:ani.id,color:'purple'});ok(r.error,'pengguna biasa tidak bisa memberi centang');
 await X.from('profiles').update({badge:'red',verified:true}).eq('id',ani.id);await W();
 let a2=(await X.from('profiles').select('*').eq('id',ani.id).single()).data;ok(!a2.badge&&!a2.verified,'tidak bisa memberi centang ke diri sendiri lewat update');
 await X.auth.signInWithPassword({email:EM('owneraliyaz.id'),password:'admin123'});
 for(const c of ['red','green','blue','yellow','purple']){r=await X.rpc('set_badge',{uid:ani.id,color:c});await W();a2=(await X.from('profiles').select('*').eq('id',ani.id).single()).data;ok(!r.error&&a2.badge===c&&a2.verified,'staff memberi centang '+c)}
 r=await X.rpc('set_badge',{uid:ani.id,color:'pink'});ok(r.error,'warna tidak valid ditolak');
 r=await X.rpc('set_badge',{uid:ani.id,color:null});await W();a2=(await X.from('profiles').select('*').eq('id',ani.id).single()).data;ok(!a2.badge&&!a2.verified,'staff mencabut centang');
 await X.auth.signInWithPassword({email:EM('gramchat.id'),password:'admin123'});
 r=await X.rpc('set_badge',{uid:ani.id,color:'green'});ok(r.error,'akun resmi gramchat.id (bukan Owner) tidak bisa memberi centang');
 process.exit()})();