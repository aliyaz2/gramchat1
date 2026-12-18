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
 const reg=async n=>{await X.auth.signUp({email:EM(n),password:'rahasia1',options:{data:{username:n}}});return (await X.from('profiles').select('*').eq('username',n).single()).data};
 const login=n=>X.auth.signInWithPassword({email:EM(n),password:'rahasia1'});
 const A=await reg('budi'),B=await reg('cici'),C=await reg('dodi');
 await login('budi');
 let r=await X.rpc('find_user',{code:B.user_code.slice(0,3)});ok(!r.data.length,'ID sebagian tidak menemukan profil');
 r=await X.rpc('find_user',{code:B.user_code.toLowerCase()});ok(r.data.length===1&&r.data[0].id===B.id,'ID lengkap menemukan profil');
 r=await X.rpc('find_user',{code:A.user_code});ok(!r.data.length,'tidak menemukan diri sendiri');
 r=await X.rpc('contact_request',{to:A.id});ok(r.error,'tidak bisa menambah diri sendiri');
 r=await X.rpc('contact_request',{to:B.id});ok(r.data==='sent','kirim permintaan');
 r=await X.rpc('contact_request',{to:B.id});ok(r.error,'permintaan ganda ditolak');
 let q=(await X.from('contact_requests').select('*')).data;ok(q.length===1&&q[0].status==='pending','pengirim melihat permintaan terkirim');
 ok(!(await X.from('contacts').select('*')).data.length,'belum jadi kontak sebelum diterima');
 r=await X.from('contact_requests').insert({from_id:C.id,to_id:A.id,status:'accepted'});ok(r.error,'insert langsung ke contact_requests ditolak');
 r=await X.from('contact_requests').update({status:'accepted'}).eq('id',q[0].id);await W();q=(await X.from('contact_requests').select('*')).data;ok(q[0].status==='pending','pengirim tidak bisa menerima sendiri via update');
 r=await X.rpc('respond_contact',{id:q[0].id,ok:true});ok(r.error,'pengirim tidak bisa merespons permintaannya sendiri');
 await login('dodi');ok(!(await X.from('contact_requests').select('*')).data.length,'pihak ketiga tidak melihat permintaan');
 r=await X.rpc('respond_contact',{id:q[0].id,ok:true});ok(r.error,'pihak ketiga tidak bisa merespons');
 await login('cici');let inc=(await X.from('contact_requests').select('*').eq('to_id',B.id)).data;ok(inc.length===1,'penerima melihat permintaan masuk');
 ok((await X.from('notifications').select('*')).data.some(n=>n.kind==='contact_request'),'penerima dapat notifikasi');
 r=await X.rpc('respond_contact',{id:inc[0].id,ok:true});ok(!r.error,'terima permintaan');await W();
 ok((await X.from('contacts').select('*')).data.some(c=>c.contact_id===A.id),'cici punya budi sebagai kontak');
 await login('budi');ok((await X.from('contacts').select('*')).data.some(c=>c.contact_id===B.id),'budi punya cici sebagai kontak (dua arah)');
 r=await X.rpc('contact_request',{to:B.id});ok(r.error,'sudah berteman ditolak');
 r=await X.rpc('remove_contact',{other:B.id});await W();ok(!(await X.from('contacts').select('*')).data.some(c=>c.contact_id===B.id)&&!(await X.from('contact_requests').select('*')).data.length,'hapus kontak menghapus hubungan dua arah');
 await login('cici');ok((await X.from('contacts').select('*')).data.some(c=>c.contact_id===A.id),'kontak cici tetap (satu arah)');
 // tolak
 await login('budi');r=await X.rpc('contact_request',{to:C.id});await login('dodi');inc=(await X.from('contact_requests').select('*').eq('to_id',C.id)).data;
 r=await X.rpc('respond_contact',{id:inc[0].id,ok:false});ok(!r.error,'tolak permintaan');ok(!(await X.from('contacts').select('*')).data.length,'ditolak: tidak jadi kontak');
 await login('budi');r=await X.rpc('contact_request',{to:C.id});ok(r.data==='sent','boleh kirim ulang setelah ditolak');
 // saling kirim -> otomatis diterima
 await login('dodi');r=await X.rpc('contact_request',{to:A.id});ok(r.data==='accepted','permintaan saling silang otomatis diterima');
 // batalkan
 const E=await reg('eko');await login('budi');await X.rpc('contact_request',{to:E.id});const pq=(await X.from('contact_requests').select('*').eq('to_id',E.id)).data[0];
 r=await X.rpc('cancel_contact_request',{id:pq.id});ok(!r.error,'batalkan permintaan terkirim');
 // blokir
 await login('eko');await X.from('blocks').insert({blocker:E.id,blocked:A.id});await login('budi');r=await X.rpc('contact_request',{to:E.id});ok(r.error,'diblokir: tidak bisa kirim permintaan');
 process.exit()})();