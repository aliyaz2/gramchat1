/* ===================== MODE LANGSUNG: database bersama lewat Artifact db + room ===================== */
async function makeLiveClient(CL){
  const db=await CL.use('db');
  if(!db)return null;
  if(!(crypto&&crypto.subtle))return null;
  const room=await CL.use('room');
  const T=TABLES.slice();
  const D={};T.forEach(t=>D[t]=[]);
  const shadow={};T.forEach(t=>shadow[t]=new Map());
  const cn=o=>JSON.stringify(o,(k,v)=>typeof v==='string'&&v.length>2000?v.length+':'+v.slice(0,64)+v.slice(-64):(v&&typeof v==='object'&&!Array.isArray(v)?Object.fromEntries(Object.entries(v).sort(([a],[b])=>a<b?-1:1)):v));
  const chain=new Map();let inflight=[];
  const enqueue=(key,fn)=>{const p=(chain.get(key)||Promise.resolve()).catch(()=>{}).then(fn);chain.set(key,p);inflight.push(p);return p};
  const tsOf=r=>r.created_at||r.joined_at||r.hidden_at||r.viewed_at||'';
  function save(d){
    T.forEach(t=>{const seen=new Set();
      d[t].forEach(r=>{const id=docId(t,r);seen.add(id);const c=cn(r);
        if(shadow[t].get(id)!==c){shadow[t].set(id,c);const body={row:JSON.parse(JSON.stringify(r)),ts:tsOf(r)};enqueue(t+'/'+id,()=>db.collection(t).doc(id).set(body))}});
      for(const id of [...shadow[t].keys()])if(!seen.has(id)){shadow[t].delete(id);enqueue(t+'/'+id,()=>db.collection(t).doc(id).delete())}})}
  async function settle(){const p=inflight;inflight=[];const r=await Promise.allSettled(p);const bad=r.find(x=>x.status==='rejected');
    if(!bad)return null;const e=bad.reason||{};
    return e.code==='invalid_argument'?'Tidak diizinkan menyimpan. Minta pemilik halaman membagikannya dengan akses Contributor, lalu muat ulang.':(e.code==='quota_exceeded'?'Penyimpanan penuh: '+(e.message||''):'Gagal menyimpan: '+(e.message||e.code||'kesalahan'))}
  const S={cur:null,uid:()=>S.cur,load:()=>D,save,settle,post:m=>{if(m.k==='b'&&room)room.emit('bus',m).catch(()=>{})},recv:null,
    userCode(d){let m=80999;d.profiles.forEach(p=>{const n=parseInt(p.user_code,10);if(n>m)m=n});return String(m+1).padStart(6,'0')},
    groupId(d){let m=1;d.groups.forEach(g=>{const n=parseInt(g.id.slice(3),10);if(n>m)m=n});return 'GRP'+String(m+1).padStart(6,'0')}};
  const eng=makeEngine(S);
  if(room)room.on('bus',m=>{if(m.isMe||!S.recv)return;S.recv(m.data)});
  let ready=false;const unsub=[];const definitive={};
  const first=T.map(t=>new Promise(res=>{
    let q=db.collection(t);q=t==='messages'?q.orderBy('ts','desc').limit(600):q.limit(1000);
    let got=false;
    unsub.push(q.onSnapshot(snap=>{
      if(!ready&&!got){if(snap.metadata.fromCache)return;got=true;definitive[t]=true;
        D[t]=[];shadow[t].clear();snap.docs.forEach(x=>{const row=(x.data()||{}).row;if(row){D[t].push(row);shadow[t].set(x.id,cn(row))}});res();return}
      snap.docChanges().forEach(ch=>{const id=ch.doc.id;
        if(ch.type==='removed'){const i=D[t].findIndex(r=>docId(t,r)===id);if(i>=0){const old=D[t][i];D[t].splice(i,1);shadow[t].delete(id);if(ready)eng.remote({table:t,eventType:'DELETE',new:{},old})}return}
        const row=(ch.doc.data()||{}).row;if(!row)return;const c=cn(row);if(shadow[t].get(id)===c)return;shadow[t].set(id,c);
        const i=D[t].findIndex(r=>docId(t,r)===id);
        if(i>=0){const old=D[t][i];D[t][i]=row;if(ready)eng.remote({table:t,eventType:'UPDATE',new:row,old})}else{D[t].push(row);if(ready)eng.remote({table:t,eventType:'INSERT',new:row,old:{}})}})
    },e=>{console.warn('db',t,e&&e.code);res()}));
    setTimeout(res,12000)}));
  await Promise.all(first);ready=true;
  const acc=makeAccounts({S,eng,D:()=>D,save,settle,key:'gc_live_sess'});
  if(definitive.groups&&definitive.users&&definitive.profiles){
    {const G0=D.groups.find(g=>g.id==='GRP000001');if(G0&&/ALIYAZ GOCHAT/.test(G0.description||'')){G0.description='Grup bawaan seluruh pengguna GramChat';save(D);await settle()}}
    if(!D.groups.some(g=>g.id==='GRP000001')){
      D.groups.push({id:'GRP000001',name:'Global',description:'Grup bawaan seluruh pengguna GramChat',avatar_url:null,owner_id:null,is_global:true,send_perm:'all',edit_perm:'admins',add_perm:'admins',approval:false,created_at:new Date().toISOString()});save(D);await settle()}
    try{await acc.seedAdmin()}catch(e){console.warn('seed',e)}}
  const FILES=new Map();
  async function shrink(file){
    if(file.type.startsWith('image/')&&file.type!=='image/gif'){
      if(file.size<=90*1024)return file;
      const img=await new Promise((res,rej)=>{const i=new Image();i.onload=()=>res(i);i.onerror=rej;i.src=URL.createObjectURL(file)});
      let sc=Math.min(1,900/Math.max(img.width,img.height)),q=.72;
      for(let n=0;n<9;n++){const c=document.createElement('canvas');c.width=Math.max(1,Math.round(img.width*sc));c.height=Math.max(1,Math.round(img.height*sc));c.getContext('2d').drawImage(img,0,0,c.width,c.height);
        const b=await new Promise(r=>c.toBlob(r,'image/jpeg',q));if(b&&b.size<=90*1024)return new File([b],'img.jpg',{type:'image/jpeg'});sc*=.78;q=Math.max(.45,q-.07)}
      throw new Error('Gambar terlalu besar untuk disimpan');}
    if(file.size>140*1024)throw new Error('Halaman ini menyimpan file langsung di database: maksimal 140 KB per file (foto dikecilkan otomatis). Video dan dokumen besar perlu hosting Supabase.');
    return file}
  const storage={from:()=>({
    async upload(path,file){try{const f=await shrink(file);const data=await new Promise((res,rej)=>{const r=new FileReader();r.onload=()=>res(r.result);r.onerror=rej;r.readAsDataURL(f)});FILES.set(path,data);return {data:{path},error:null}}catch(e){return {error:{message:e.message}}}},
    getPublicUrl:path=>({data:{publicUrl:FILES.get(path)||''}})})};
  return {auth:acc.auth,from:eng.from,rpc:eng.rpc,channel:eng.channel,removeChannel:eng.removeChannel,storage,_stop:()=>unsub.forEach(u=>u())};
}
