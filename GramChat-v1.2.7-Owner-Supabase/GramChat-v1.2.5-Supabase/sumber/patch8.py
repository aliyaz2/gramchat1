# p7 -> p8: penyimpanan lokal (IndexedDB) untuk chat/media/panggilan + hapus riwayat panggilan + ack ke Supabase
import sys
a=open('v125/p7.html',encoding='utf-8').read()
def rep(x,y,cnt=1):
    global a
    assert x in a,'MISSING: '+x[:100]
    a=a.replace(x,y,cnt)

LOCAL = r'''
/* ================= GRAMCHAT v1.2.5 DATABASE LOKAL (IndexedDB) =================
   Riwayat chat, foto/video/dokumen/suara, dan riwayat panggilan disimpan di perangkat ini.
   Server Supabase hanya meneruskan pesan; setelah semua penerima menyimpan salinan lokal,
   pesan dihapus dari server (gramchat_ack_local). Data lokal tidak ikut terhapus saat logout. */
const GL=(()=>{
 let dbp;const NAME='gramchat-local-v2';
 function db(){if(dbp)return dbp;dbp=new Promise((res,rej)=>{if(!('indexedDB'in window))return rej(Error('IndexedDB tidak tersedia'));
  const q=indexedDB.open(NAME,1);q.onupgradeneeded=()=>{const d=q.result;
   d.createObjectStore('messages',{keyPath:['user_id','id']});d.createObjectStore('media',{keyPath:['user_id','message_id']});d.createObjectStore('calls',{keyPath:['user_id','id']})};
  q.onsuccess=()=>res(q.result);q.onerror=()=>rej(q.error)});return dbp}
 const run=async(store,mode,fn)=>{const d=await db();return new Promise((res,rej)=>{const tx=d.transaction(store,mode),st=tx.objectStore(store);let out;try{out=fn(st)}catch(e){return rej(e)}tx.oncomplete=()=>res(out&&'result'in out?out.result:out);tx.onerror=()=>rej(tx.error);tx.onabort=()=>rej(tx.error)})};
 const mine=(store,uid)=>run(store,'readonly',st=>st.getAll()).then(r=>r.filter(x=>x.user_id===uid));
 return {
  ok:async()=>{try{await db();return true}catch{return false}},
  putMsgs:(uid,rows)=>rows?.length?run('messages','readwrite',st=>{rows.forEach(m=>m?.id&&st.put({...m,user_id:uid,_cached_at:Date.now()}))}).catch(e=>console.warn('lokal',e)):0,
  msgs:uid=>mine('messages',uid).catch(()=>[]),
  delMsgs:(uid,ids)=>run('messages','readwrite',st=>ids.forEach(i=>st.delete([uid,i]))).catch(()=>0),
  putMedia:(uid,mid,blob,name)=>run('media','readwrite',st=>st.put({user_id:uid,message_id:mid,blob,name,type:blob.type,saved_at:Date.now()})).then(()=>true).catch(()=>false),
  media:uid=>mine('media',uid).catch(()=>[]),
  putCalls:(uid,rows)=>rows?.length?run('calls','readwrite',st=>rows.forEach(c=>c?.id&&st.put({...c,user_id:uid}))).catch(()=>0):0,
  calls:uid=>mine('calls',uid).catch(()=>[]),
  getCall:(uid,id)=>run('calls','readonly',st=>st.get([uid,id])).catch(()=>null),
  hideCalls:async(uid,ids)=>{const all=await mine('calls',uid);const set=new Set(ids);await run('calls','readwrite',st=>all.forEach(c=>{if(set.has(c.id))st.put({...c,hidden:true})}))},
  clearUser:async uid=>{for(const s of ['messages','media'])await run(s,'readwrite',st=>st.openCursor().onsuccess=e=>{const c=e.target.result;if(c){if(c.value.user_id===uid)c.delete();c.continue()}})},
  usage:async()=>{try{return await navigator.storage?.estimate?.()}catch{return null}}
 };
})();
const LOC={blob:{},ack:new Set(),timer:null,callsHidden:new Set()};
const mu=m=>LOC.blob[m.id]||m.media_url;           /* URL media: salinan lokal lebih dulu */
async function localSave(rows){            /* simpan pesan + media ke perangkat, lalu beri tahu server */
  if(!me||!rows.length)return;await GL.putMsgs(me.id,rows);
  const ids=[];
  for(const m of rows){
    if(m.deleted){ids.push(m.id);continue}
    if(m.media_url&&['image','video','file','voice','sticker','gif'].includes(m.kind)&&!LOC.blob[m.id]){
      try{const r=await fetch(m.media_url);if(!r.ok)throw 0;const b=await r.blob();if(await GL.putMedia(me.id,m.id,b,m.media_name)){LOC.blob[m.id]=URL.createObjectURL(b);ids.push(m.id)}}
      catch{ /* gagal unduh: jangan ack agar server tetap menyimpan media */ }
    }else ids.push(m.id);
  }
  ackQ(ids);
}
function ackQ(ids){ids.forEach(i=>LOC.ack.add(i));clearTimeout(LOC.timer);LOC.timer=setTimeout(ackFlush,1500)}
async function ackFlush(){
  const ids=[...LOC.ack];LOC.ack.clear();if(!ids.length||!sb)return;
  for(let i=0;i<ids.length;i+=100){
    const {data,error}=await sb.rpc('gramchat_ack_local',{ids:ids.slice(i,i+100)});
    if(error){console.warn('ack',error.message);continue}
    if(data&&data.length)sb.storage.from('media').remove(data).then(()=>{},()=>{});
  }
}
async function localLoad(){               /* gabungkan riwayat lokal + media ke state */
  const [ms,md]=await Promise.all([GL.msgs(me.id),GL.media(me.id)]);
  md.forEach(x=>{if(x.blob&&!LOC.blob[x.message_id])LOC.blob[x.message_id]=URL.createObjectURL(x.blob)});
  return ms.map(({user_id,_cached_at,...m})=>m);
}
'''
rep("/* ===================== REALTIME ===================== */",LOCAL+"\n/* ===================== REALTIME ===================== */")

# --- loadAll: gabung server + lokal
rep("  S.msgs=(m.data||[]).reverse();\n",
"""  const srv=(m.data||[]).reverse();
  const loc=await localLoad();const known=new Set(srv.map(x=>x.id));
  S.msgs=srv.concat(loc.filter(x=>!known.has(x.id))).sort((x,y)=>new Date(x.created_at)-new Date(y.created_at));
  localSave(srv);   /* tidak ditunggu: simpan + ack di latar belakang */
""")
# --- realtime INSERT / UPDATE / DELETE
rep("if(S.msgs.some(x=>x.id===m.id))return;S.msgs.push(m);await need([m.sender_id]);",
    "if(S.msgs.some(x=>x.id===m.id))return;S.msgs.push(m);localSave([m]);await need([m.sender_id]);")
rep("else if(p.eventType==='DELETE'){S.msgs=S.msgs.filter(x=>x.id!==p.old.id);if(S.cur)renderMsgs();renderSide()}",
    "else if(p.eventType==='DELETE'){const o=S.msgs.find(x=>x.id===p.old.id);if(o&&o.expires_at&&!liveMsg(o)){S.msgs=S.msgs.filter(x=>x!==o);GL.delMsgs(me.id,[o.id]);if(S.cur)renderMsgs();renderSide()}}  /* dihapus server karena sudah tersimpan lokal: riwayat tetap */")

# UPDATE realtime: simpan lagi + ack ulang ketika status 'read'
rep("else if(p.eventType==='UPDATE'){const i=S.msgs.findIndex(x=>x.id===m.id);if(i>=0){S.msgs[i]=m;",
    "else if(p.eventType==='UPDATE'){const i=S.msgs.findIndex(x=>x.id===m.id);if(i>=0){S.msgs[i]=m;GL.putMsgs(me.id,[m]);if(m.status==='read'||m.deleted)ackQ([m.id]);")
rep("if(!S.msgs.some(x=>x.id===data.id))S.msgs.push(data);if(!key){S.reply=null",
    "if(!S.msgs.some(x=>x.id===data.id)){S.msgs.push(data);localSave([data])}if(!key){S.reply=null")
rep("sb.rpc('mark_read',{other:m.sender_id}).then(()=>{})","sb.rpc('mark_read',{other:m.sender_id}).then(()=>ackQ(S.msgs.filter(x=>x.sender_id===m.sender_id&&x.recipient_id===me.id).slice(-50).map(x=>x.id)))")

rep("""b=`<img src="${esc(m.media_url)}" loading="lazy" data-z="1">`""","""b=`<img src="${esc(mu(m))}" loading="lazy" data-z="1">`""")
rep("""b=`<video src="${esc(m.media_url)}" controls preload="metadata"></video>`""","""b=`<video src="${esc(mu(m))}" controls preload="metadata"></video>`""")
rep("""b=`<a href="${esc(m.media_url)}" target="_blank" rel="noopener" style="color:inherit">""","""b=`<a href="${esc(mu(m))}" ${LOC.blob[m.id]?`download="${esc(m.media_name||'dokumen')}"`:'target="_blank"'} rel="noopener" style="color:inherit">""")
rep("""b=m.media_url?`<img src="${esc(m.media_url)}">`""","""b=m.media_url?`<img src="${esc(mu(m))}">`""")
rep("""med.map(m=>m.kind==='video'?`<video src="${esc(m.media_url)}" controls preload="metadata"></video>`:`<img src="${esc(m.media_url)}" data-z="1" alt="">`)""",
    """med.map(m=>m.kind==='video'?`<video src="${esc(mu(m))}" controls preload="metadata"></video>`:`<img src="${esc(mu(m))}" data-z="1" alt="">`)""")
rep("const x=new Audio(m.media_url);","const x=new Audio(mu(m));")
rep("const ok=await send({kind:m.kind,body:m.body,media_url:m.media_url,media_name:m.media_name},t.key);",
    """let mUrl=m.media_url;if(LOC.blob[m.id]){try{const bl=await (await fetch(LOC.blob[m.id])).blob();mUrl=await upload(new File([bl],m.media_name||'file',{type:bl.type}),me.id)}catch(e){toast(e.message||'Gagal menyiapkan media');return}}
    const ok=await send({kind:m.kind,body:m.body,media_url:mUrl,media_name:m.media_name},t.key);""")

i=a.index("async function paneCalls(h,p){");j=a.index("/* ---------- Profil ---------- */")
a=a[:i]+open('/tmp/p8_calls.js',encoding='utf-8').read()+"\n"+a[j:]
rep("sb.rpc('purge_expired').then(()=>{});","sb.rpc('purge_expired').then(()=>{});syncCalls();")
rep(open('/tmp/p8_set_old.txt',encoding='utf-8').read().rstrip('\n'),open('/tmp/p8_set_new.txt',encoding='utf-8').read().rstrip('\n'))
open('v125/p8.html','w',encoding='utf-8').write(a)
print('p8 ok',len(a))
