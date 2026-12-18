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
 const rows=async t=>(await X.from(t).select('*')).data||[];
 const A=await reg('anto'),B=await reg('bela'),C=await reg('cakra'),D=await reg('dewi'),F=await reg('fajar');
 // pertemanan dua arah B-C
 await login('bela');await X.rpc('contact_request',{to:C.id});await login('cakra');let rq=(await rows('contact_requests'))[0];await X.rpc('respond_contact',{id:rq.id,ok:true});
 // ===== KOMUNITAS =====
 await login('anto');let r=await X.rpc('community_create',{name:'  '});ok(r.error,'nama komunitas kosong ditolak');
 r=await X.rpc('community_create',{name:'Komunitas Uji',desc:'d',rules:'Saling menghormati'});const CID=r.data;ok(CID,'buat komunitas');
 let inv=(await rows('community_invites'))[0];ok(inv&&inv.code.startsWith('KM'),'kode undangan komunitas dibuat');
 await login('bela');ok(!(await rows('communities')).length,'non-anggota tidak melihat komunitas');
 r=await X.rpc('community_preview',{q:inv.code});ok(r.data.length===1&&r.data[0].members===1,'preview lewat tautan');
 r=await X.rpc('community_preview',{q:inv.code+'x'});ok(!r.data.length,'kode salah tidak menampilkan apa pun');
 r=await X.rpc('community_join',{q:inv.code});ok(r.data==='joined:'+CID,'bela bergabung');
 r=await X.rpc('community_post',{c:CID,body:'halo'});ok(r.error,'anggota biasa tidak bisa membuat pengumuman');
 await login('cakra');await X.rpc('community_join',{q:inv.code});await login('dewi');await X.rpc('community_join',{q:inv.code});
 await login('anto');r=await X.rpc('community_post',{c:CID,body:'Selamat datang',kind:'text'});ok(!r.error,'admin membuat pengumuman');
 r=await X.rpc('community_post',{c:CID,body:'',kind:'text'});ok(r.error,'pengumuman kosong ditolak');
 r=await X.rpc('community_post',{c:CID,body:'x',kind:'script'});ok(r.error,'jenis tidak valid ditolak');
 ok((await rows('community_members')).length===4,'admin melihat semua anggota');
 await login('bela');ok((await rows('community_posts')).length===1,'anggota melihat pengumuman');
 let mm=await rows('community_members');ok(mm.some(m=>m.user_id===B.id)&&mm.some(m=>m.user_id===C.id)&&!mm.some(m=>m.user_id===D.id)&&!mm.some(m=>m.user_id===A.id),'anggota biasa hanya melihat dirinya + kontak dua arah (bukan semua ID)');
 await login('dewi');mm=await rows('community_members');ok(mm.length===1,'anggota tanpa kontak hanya melihat dirinya');
 r=await X.rpc('community_view',{c:CID});ok(r.data.members===4,'jumlah anggota tetap bisa dilihat');
 await login('fajar');r=await X.rpc('community_view',{c:CID});ok(r.error,'non-anggota tidak bisa community_view');
 r=await X.from('community_posts').insert({community_id:CID,author_id:F.id,body:'x',kind:'text'});ok(r.error,'insert langsung ditolak');
 // grup di komunitas
 await login('anto');const G=(await X.rpc('group_create',{p_name:'Grup A',p_desc:'',p_members:[]})).data;
 r=await X.rpc('community_add_group',{c:CID,g:G});ok(!r.error,'admin menambah grup ke komunitas');
 r=await X.rpc('community_create_group',{c:CID,name:'Grup Baru'});ok(!r.error&&r.data,'buat grup baru dalam komunitas');
 r=await X.rpc('community_view',{c:CID});ok(r.data.groups.length===2,'komunitas memiliki banyak grup');
 await login('bela');r=await X.rpc('community_join_group',{c:CID,g:G});ok(!r.error,'anggota bergabung ke grup komunitas');ok(!!(await rows('groups')).find(g=>g.id===G),'anggota melihat grup setelah bergabung');
 await login('fajar');r=await X.rpc('community_join_group',{c:CID,g:G});ok(r.error,'non-anggota tidak bisa gabung grup komunitas');
 await login('bela');r=await X.rpc('community_add_group',{c:CID,g:G});ok(r.error,'anggota biasa tidak bisa menambah grup');
 // peran
 r=await X.rpc('community_set_role',{c:CID,u:C.id,r:'admin'});ok(r.error,'anggota biasa tidak bisa mengangkat admin');
 await login('anto');r=await X.rpc('community_set_role',{c:CID,u:B.id,r:'admin'});ok(!r.error,'pemilik mengangkat admin');
 await login('bela');ok((await rows('community_members')).length===4,'admin melihat seluruh anggota');
 r=await X.rpc('community_kick',{c:CID,u:A.id});ok(r.error,'admin tidak bisa mengeluarkan pemilik');
 r=await X.rpc('community_set_role',{c:CID,u:A.id,r:'member'});ok(r.error,'admin tidak bisa mengubah pemilik');
 r=await X.rpc('community_transfer',{c:CID,u:B.id});ok(r.error,'admin tidak bisa memindahkan kepemilikan');
 r=await X.rpc('community_delete',{c:CID});ok(r.error,'admin tidak bisa menghapus komunitas');
 r=await X.rpc('community_kick',{c:CID,u:D.id});ok(!r.error,'admin mengeluarkan anggota');
 r=await X.rpc('community_invite_new',{c:CID});const newCode=r.data;ok(newCode&&newCode!==inv.code,'admin membuat tautan baru');
 await login('fajar');r=await X.rpc('community_join',{q:inv.code});ok(r.error,'tautan lama tidak berlaku');
 await login('anto');r=await X.rpc('community_leave',{c:CID});ok(r.error,'pemilik harus pindahkan kepemilikan dulu');
 r=await X.rpc('community_transfer',{c:CID,u:B.id});ok(!r.error,'pemilik memindahkan kepemilikan');
 ok((await X.from('communities').select('*').eq('id',CID).single()).data.owner_id===B.id,'pemilik baru tercatat');
 r=await X.rpc('community_leave',{c:CID});ok(!r.error,'pemilik lama keluar');
 await login('bela');r=await X.rpc('community_delete',{c:CID});ok(!r.error&&!(await rows('communities')).length,'pemilik baru menghapus komunitas');
 // ===== SALURAN =====
 await login('anto');r=await X.rpc('channel_create',{name:'Kabar Anto',desc:'tes'});const CH=r.data;ok(CH,'buat saluran');
 const ch=(await rows('channels'))[0];ok(ch.code.startsWith('SL')&&ch.owner_id===A.id,'saluran punya kode & pemilik');
 await login('fajar');ok(!(await rows('channels')).length,'non-pengikut tidak melihat saluran');
 r=await X.rpc('channel_preview',{q:ch.code});ok(r.data[0].followers===0,'preview saluran');
 await login('anto');r=await X.rpc('channel_post',{c:CH,body:'Postingan lama',kind:'text'});ok(!r.error,'pemilik membuat postingan');
 await new Promise(r=>setTimeout(r,30));
 await login('bela');r=await X.rpc('channel_follow',{q:ch.code});ok(r.data==='followed:'+CH,'bela mengikuti');
 await login('cakra');await X.rpc('channel_follow',{q:ch.code});await login('dewi');await X.rpc('channel_follow',{q:ch.code});
 await login('bela');ok(!(await rows('channel_posts')).length,'pengikut baru TIDAK melihat postingan lama');
 await login('anto');await X.rpc('channel_post',{c:CH,body:'Postingan baru',kind:'text'});await login('bela');
 let ps=await rows('channel_posts');ok(ps.length===1&&ps[0].body==='Postingan baru','pengikut melihat postingan sejak mengikuti');
 ok((await rows('channel_followers')).length===1,'pengikut hanya melihat baris dirinya');
 await login('anto');ok(!(await rows('channel_followers')).length,'PEMILIK tidak bisa melihat daftar pengikut');
 r=await X.rpc('channel_stats',{c:CH});ok(r.data.followers===3&&r.data.role==='owner','pemilik hanya melihat jumlah pengikut');
 r=await X.rpc('channel_friends',{c:CH});ok(r.error,'pemilik tidak bisa melihat teman-pengikut');
 await login('bela');r=await X.rpc('channel_friends',{c:CH});ok(r.data.length===1&&r.data[0].id===C.id,'bela melihat teman dua arahnya (cakra) yang ikut');
 await login('dewi');r=await X.rpc('channel_friends',{c:CH});ok(r.data.length===0,'pengikut tanpa teman: tidak ada yang tampil (tidak bocor)');
 await login('fajar');r=await X.rpc('channel_friends',{c:CH});ok(r.error,'non-pengikut tidak bisa melihat teman-pengikut');
 r=await X.from('channel_posts').insert({channel_id:CH,author_id:F.id,body:'x',kind:'text'});ok(r.error,'insert langsung ke postingan ditolak');
 await login('bela');r=await X.rpc('channel_post',{c:CH,body:'saya posting'});ok(r.error,'pengikut tidak bisa posting');
 r=await X.rpc('channel_admin_link_new',{c:CH});ok(r.error,'pengikut tidak bisa membuat tautan admin');
 // tautan admin sekali pakai
 await login('anto');r=await X.rpc('channel_admin_link_new',{c:CH});const L1=r.data;ok(L1&&L1.startsWith('AD')&&L1.length>=18,'pemilik membuat tautan admin');
 r=await X.rpc('channel_admin_link_use',{q:L1});ok(r.error,'pemilik tidak bisa memakai tautannya sendiri');
 ok((await rows('channel_admin_links')).some(l=>l.code===L1&&!l.used_by),'tautan masih belum terpakai');
 await login('bela');r=await X.rpc('channel_admin_link_info',{q:L1});ok(r.data.valid,'info tautan valid');
 r=await X.rpc('channel_admin_link_use',{q:L1});ok(!r.error,'bela menjadi admin lewat tautan');
 ok(!(await rows('channel_followers')).length,'bela tidak lagi pengikut (jadi admin)');
 r=await X.rpc('channel_post',{c:CH,body:'dari admin'});ok(!r.error,'admin bisa posting');
 await login('cakra');r=await X.rpc('channel_admin_link_use',{q:L1});ok(r.error,'tautan SEKALI PAKAI: pemakaian kedua ditolak');
 r=await X.rpc('channel_admin_link_info',{q:L1});ok(!r.data.valid,'info tautan terpakai = tidak valid');
 await login('bela');r=await X.rpc('channel_admin_link_use',{q:L1});ok(r.error,'admin tak bisa memakai ulang');
 ok(!(await rows('channel_followers')).length,'admin tidak melihat daftar pengikut');
 r=await X.rpc('channel_admin_link_new',{c:CH});ok(r.error,'admin tidak bisa membuat tautan admin');
 r=await X.rpc('channel_admin_remove',{c:CH,u:A.id});ok(r.error,'admin tidak bisa menyingkirkan pemilik/admin lain');
 r=await X.rpc('channel_delete',{c:CH});ok(r.error,'admin tidak bisa menghapus saluran');
 r=await X.rpc('channel_friends',{c:CH});ok(r.error,'admin bukan pengikut: tidak lihat teman-pengikut');
 r=await X.rpc('channel_update',{c:CH,name:'Nama baru',owner_id:B.id});ok(!r.error,'admin boleh ubah info');
 ok((await X.from('channels').select('*').eq('id',CH).single()).data.owner_id===A.id,'admin TIDAK bisa menjadi pemilik');
 r=await X.rpc('channel_transfer',{c:CH,u:B.id});ok(r.error,'tidak ada fitur pindah kepemilikan saluran');
 r=await X.from('channels').update({owner_id:B.id}).eq('id',CH);await W();ok((await X.from('channels').select('*').eq('id',CH).single()).data.owner_id===A.id,'update langsung owner_id ditolak');
 r=await X.from('channel_admins').insert({channel_id:CH,user_id:F.id});ok(r.error,'insert admin langsung ditolak');
 // pencabutan
 await login('anto');r=await X.rpc('channel_admin_link_new',{c:CH});const L2=r.data;r=await X.rpc('channel_admin_link_revoke',{code:L2});ok(!r.error,'pemilik mencabut tautan');
 await login('fajar');r=await X.rpc('channel_admin_link_use',{q:L2});ok(r.error,'tautan yang dicabut tidak bisa dipakai');
 r=await X.rpc('channel_admin_link_use',{q:'ADsalahsalahsalahsalah'});ok(r.error,'tautan palsu ditolak');
 await login('anto');r=await X.rpc('channel_admin_remove',{c:CH,u:B.id});ok(!r.error,'pemilik mencabut admin');
 await login('bela');r=await X.rpc('channel_post',{c:CH,body:'x'});ok(r.error,'mantan admin tidak bisa posting');
 // hapus postingan
 await login('anto');const all=await rows('channel_posts');r=await X.rpc('channel_post_delete',{id:all[0].id});ok(!r.error,'pemilik menghapus postingan');
 r=await X.rpc('channel_unfollow',{c:CH});
 await login('cakra');r=await X.rpc('channel_unfollow',{c:CH});await W();ok(!(await rows('channels')).length,'berhenti mengikuti: saluran hilang dari daftar');
 await login('anto');r=await X.rpc('channel_delete',{c:CH});ok(!r.error&&!(await rows('channels')).length&&!(await rows('channel_posts')).length,'pemilik menghapus saluran & isinya');
 process.exit()})();