/* ===================== MODE DEMO LOKAL (pengganti Supabase) =====================
   Data disimpan di localStorage browser ini; sinkron antar-tab lewat BroadcastChannel.
   Hanya untuk mencoba aplikasi. Bukan database online dan tidak lintas perangkat. */
const TABLES=['users','profiles','wa_numbers','contacts','blocks','groups','group_members','group_invites','messages','reactions','hidden_chats','statuses','status_views','calls','notifications','chat_settings','message_reads','hidden_msgs','scheduled','contact_requests','communities','community_members','community_groups','community_invites','community_posts','channels','channel_admins','channel_followers','channel_posts','channel_admin_links','badges'];
const PK={wa_numbers:['user_id'],group_members:['group_id','user_id'],group_invites:['code'],contacts:['owner','contact_id'],hidden_chats:['user_id','chat_key'],status_views:['status_id','viewer_id'],blocks:['blocker','blocked'],reactions:['message_id','user_id','emoji'],chat_settings:['chat_id'],message_reads:['message_id','user_id'],hidden_msgs:['user_id','message_id'],community_members:['community_id','user_id'],community_groups:['community_id','group_id'],community_invites:['code'],channel_admins:['channel_id','user_id'],channel_followers:['channel_id','user_id'],channel_admin_links:['code'],badges:['user_id']};
const encId=s=>String(s).replace(/[^A-Za-z0-9_.:+-]/g,c=>'@'+c.codePointAt(0).toString(16)+'@');
const docId=(t,r)=>PK[t]?PK[t].map(k=>encId(r[k])).join('~'):r.id;
const canon=o=>JSON.stringify(o,(k,v)=>v&&typeof v==='object'&&!Array.isArray(v)?Object.fromEntries(Object.entries(v).sort(([a],[b])=>a<b?-1:1)):v);
const ADMS=[{user:'gramchat.id',code:'GRAMCHAT',id:'adm-aliyazgochat-id',old:'aliyazgochat.id',role:'admin',badge:'red'},{user:'owneraliyaz.id',code:'ALIYAZGRP',id:'adm-owneraliyaz-id',role:'owner',badge:'red'}];
const ADMIN_USER=ADMS[0].user,ADMIN_CODE=ADMS[0].code,ADMIN_ID=ADMS[0].id;
const BADGES=['red','green','blue','yellow','purple'];
const admOf=id=>ADMS.find(a=>a.id===id),reservedName=u=>ADMS.some(a=>a.user===u||a.old===u);
function makeEngine(S){
const rnd=()=>crypto.randomUUID(),now=()=>new Date().toISOString();
let EV=[];const L=[];
const ev=(t,type,n,o)=>EV.push({table:t,eventType:type,new:n||{},old:o||{}});
const uid=()=>S.uid();
const code8=()=>[...crypto.getRandomValues(new Uint8Array(8))].map(x=>'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789'[x%56]).join('');
const load=()=>S.load(),save=d=>S.save(d);
function mkProfile(d,id,username,silent,country){
  const ao=admOf(id),adm=!!ao;
  const p={id,username,user_code:adm?ao.code:S.userCode(d),country:adm?'ID':(country||'ID'),verified:adm,badge:adm?ao.badge:null,bio:'',avatar_url:null,online:false,last_seen:now(),privacy:{},created_at:now()};
  d.profiles.push(p);
  const m={group_id:'GRP000001',user_id:id,role:adm?ao.role:'member',joined_at:now()};d.group_members.push(m);
  const G=d.groups.find(g=>g.id==='GRP000001');if(adm&&ao.role==='owner'&&G)G.owner_id=id;if(!silent)ev('group_members','INSERT',m);return p}
const mem=(d,g,u)=>d.group_members.some(m=>m.group_id===g&&m.user_id===u&&m.role!=='pending');
const adm=(d,g,u)=>d.group_members.some(m=>m.group_id===g&&m.user_id===u&&(m.role==='owner'||m.role==='admin'));
const roleOf=(d,g,u)=>d.group_members.find(m=>m.group_id===g&&m.user_id===u)?.role;
const prof=(d,id)=>d.profiles.find(p=>p.id===id);
const badgeOf=(d,id)=>{const b=d.badges.find(x=>x.user_id===id);if(b)return b.color||null;const p=d.profiles.find(x=>x.id===id);const a=ADMS.find(x=>x.id===id);return (p&&p.badge)||(a?a.badge:null)||null};
const ovl=(d,p)=>{const b=badgeOf(d,p.id);return {...p,badge:b,verified:!!b}};
const cmem=(d,c,u)=>d.community_members.find(m=>m.community_id===c&&m.user_id===u);
const crole=(d,c,u)=>cmem(d,c,u)?.role;
const cadm=(d,c,u)=>['owner','admin'].includes(crole(d,c,u));
const mutual=(d,a,b)=>d.contact_requests.some(r=>r.status==='accepted'&&((r.from_id===a&&r.to_id===b)||(r.from_id===b&&r.to_id===a)));
const chOf=(d,c)=>d.channels.find(x=>x.id===c);
const chRole=(d,c,u)=>{const ch=chOf(d,c);if(!ch||!u)return null;if(ch.owner_id===u)return 'owner';if(d.channel_admins.some(a=>a.channel_id===c&&a.user_id===u))return 'admin';if(d.channel_followers.some(f=>f.channel_id===c&&f.user_id===u))return 'follower';return null};
const chMgr=(d,c,u)=>{const r=chRole(d,c,u);return r==='owner'||r==='admin'};
function canDm(d,r,u){if(!u||!r||u===r)return false;
  if(d.blocks.some(b=>(b.blocker===r&&b.blocked===u)||(b.blocker===u&&b.blocked===r)))return false;
  return (prof(d,r)?.privacy?.msg||'everyone')!=='contacts'||d.contacts.some(c=>c.owner===r&&c.contact_id===u)}
function canSeeStatus(d,o,u){if(o===u)return true;if(d.blocks.some(b=>b.blocker===o&&b.blocked===u))return false;
  const p=prof(d,o)?.privacy?.status||'everyone';return p==='everyone'||(p==='contacts'&&d.contacts.some(c=>c.owner===o&&c.contact_id===u))}
function canSend(d,g,u){const G=d.groups.find(x=>x.id===g);return !!G&&mem(d,g,u)&&(G.send_perm==='all'||adm(d,g,u))}
function vis(d,t,r,u){if(!u)return t==='profiles';
  switch(t){
   case'profiles':return true;
   case'messages':if(r.expires_at&&new Date(r.expires_at)<=new Date())return false;return r.sender_id===u||r.recipient_id===u||(!!r.group_id&&mem(d,r.group_id,u));
   case'reactions':{const m=d.messages.find(x=>x.id===r.message_id);return !!m&&vis(d,'messages',m,u)}
   case'groups':return mem(d,r.id,u);
   case'group_members':return r.user_id===u||mem(d,r.group_id,u)||adm(d,r.group_id,u);
   case'group_invites':return adm(d,r.group_id,u);
   case'wa_numbers':return r.user_id===u||r.public===true;case'contacts':return r.owner===u;case'blocks':return r.blocker===u;case'hidden_chats':case'notifications':return r.user_id===u;
   case'calls':return r.caller===u||r.callee===u;
   case'chat_settings':return canChat(d,r.chat_id,u);
   case'message_reads':{const m=d.messages.find(x=>x.id===r.message_id);return r.user_id===u||(!!m&&m.sender_id===u)}
   case'hidden_msgs':case'scheduled':return r.user_id===u;
   case'contact_requests':return r.from_id===u||r.to_id===u;
   case'badges':return true;
   case'communities':return !!cmem(d,r.id,u);
   case'community_members':return r.user_id===u||cadm(d,r.community_id,u)||(!!cmem(d,r.community_id,u)&&mutual(d,u,r.user_id));
   case'community_groups':case'community_posts':return !!cmem(d,r.community_id,u);
   case'community_invites':return cadm(d,r.community_id,u);
   case'channels':return chRole(d,r.id,u)!==null;
   case'channel_admins':return chMgr(d,r.channel_id,u);
   case'channel_followers':return r.user_id===u;
   case'channel_admin_links':return chOf(d,r.channel_id)?.owner_id===u;
   case'channel_posts':{const ro=chRole(d,r.channel_id,u);if(ro==='owner'||ro==='admin')return true;if(ro!=='follower')return false;const f=d.channel_followers.find(x=>x.channel_id===r.channel_id&&x.user_id===u);return new Date(r.created_at)>=new Date(f.followed_at)}
   case'statuses':return new Date(r.expires_at)>new Date()&&canSeeStatus(d,r.user_id,u);
   case'status_views':{const s=d.statuses.find(x=>x.id===r.status_id);return r.viewer_id===u||(!!s&&s.user_id===u)}
  }return false}
function canChat(d,cid,u){cid=String(cid||'');if(cid.startsWith('g:'))return mem(d,cid.slice(2),u);
  if(cid.startsWith('d:')){const [a,b]=cid.slice(2).split('_');return !!u&&(u===a||u===b)}return false}
function pinOk(d,r,u,old){if(!r.pinned||(old&&old.pinned===r.pinned))return true;const m=d.messages.find(x=>x.id===r.pinned);if(!m)return false;
  const k=m.group_id?'g:'+m.group_id:'d:'+[m.sender_id,m.recipient_id].sort().join('_');if(k!==r.chat_id)return false;
  return m.sender_id===u||(!!m.group_id&&adm(d,m.group_id,u))}
const canIns=(d,t,r,u)=>{switch(t){
  case'chat_settings':return canChat(d,r.chat_id,u)&&r.updated_by===u&&pinOk(d,r,u,null);
  case'message_reads':{const m=d.messages.find(x=>x.id===r.message_id);return r.user_id===u&&!!m&&vis(d,'messages',m,u)}
  case'hidden_msgs':case'scheduled':return r.user_id===u;
  case'messages':return r.sender_id===u&&((!r.group_id&&!!r.recipient_id&&canDm(d,r.recipient_id,u))||(!!r.group_id&&!r.recipient_id&&canSend(d,r.group_id,u)));
  case'reactions':return r.user_id===u&&vis(d,'reactions',r,u);
  case'wa_numbers':return r.user_id===u;case'contacts':return r.owner===u;case'blocks':return r.blocker===u;case'hidden_chats':return r.user_id===u;
  case'statuses':return r.user_id===u;case'status_views':return r.viewer_id===u;case'calls':return r.caller===u&&canDm(d,r.callee,u)}return false};
const canWr=(t,r,u,d)=>{switch(t){
  case'chat_settings':return !!d&&canChat(d,r.chat_id,u);
  case'message_reads':case'hidden_msgs':case'scheduled':return r.user_id===u}
  return ({wa_numbers:r.user_id===u,profiles:r.id===u,contacts:r.owner===u,hidden_chats:r.user_id===u,notifications:r.user_id===u,calls:r.caller===u||r.callee===u,blocks:r.blocker===u,statuses:r.user_id===u,reactions:r.user_id===u,status_views:r.viewer_id===u})[t]||false};
const DEF={messages:()=>({id:rnd(),expires_at:null,edited:false,body:'',kind:'text',media_url:null,media_name:null,reply_to:null,status:'sent',deleted:false,recipient_id:null,group_id:null,created_at:now()}),
  statuses:()=>({id:rnd(),kind:'text',body:null,bg:null,media_url:null,created_at:now(),expires_at:new Date(Date.now()+864e5).toISOString()}),
  calls:()=>({id:rnd(),kind:'voice',status:'calling',duration:0,created_at:now()}),notifications:()=>({id:rnd(),read:false,created_at:now()}),
  scheduled:()=>({id:rnd(),created_at:now()}),message_reads:()=>({read_at:now()}),chat_settings:()=>({updated_at:now()}),contacts:()=>({alias:null}),hidden_chats:()=>({hidden_at:now()}),status_views:()=>({viewed_at:now()})};
const RLS=()=>new Error('new row violates row-level security policy');
function local(x){const d=load(),me=uid();if(x.table==='badges'){const bu=(x.new&&x.new.user_id)||(x.old&&x.old.user_id),bp=d.profiles.find(q=>q.id===bu);if(!bp)return;x={table:'profiles',eventType:'UPDATE',new:bp,old:bp}}
  if(x.table==='profiles'&&x.new&&x.new.id)x={...x,new:ovl(d,x.new)};
  L.filter(l=>l.live&&l.pg&&l.table===x.table&&(l.event==='*'||l.event===x.eventType)).forEach(l=>{
    const row=x.eventType==='DELETE'?x.old:x.new;if(vis(d,x.table,row,me))setTimeout(()=>l.cb({eventType:x.eventType,new:x.new,old:x.old,table:x.table}),0)})}
function flush(){const e=EV;EV=[];e.forEach(x=>{local(x);S.post({k:'pg',e:x})})}
S.recv=o=>{if(o.k==='pg')local(o.e);else if(o.k==='b')L.filter(l=>l.live&&l.bcast&&l.name===o.name&&l.event===o.event).forEach(l=>l.cb({payload:o.payload}))};

class B{
  constructor(t){this.t=t;this.op='select';this.f=[];this.ord=null;this.lim=null;this.mode=null;this.ret=false;this.cols='*'}
  select(c){this.cols=c||'*';if(this.op!=='select')this.ret=true;return this}
  insert(r){this.op='insert';this.rows=Array.isArray(r)?r:[r];return this}
  upsert(r){this.op='upsert';this.rows=Array.isArray(r)?r:[r];return this}
  update(o){this.op='update';this.obj=o;return this}
  delete(){this.op='delete';return this}
  eq(k,v){this.f.push(r=>r[k]===v);return this}
  neq(k,v){this.f.push(r=>r[k]!==v);return this}
  gt(k,v){this.f.push(r=>new Date(r[k])>new Date(v));return this}
  in(k,a){this.f.push(r=>a.includes(r[k]));return this}
  ilike(k,p){const s=String(p).replace(/%/g,'').toLowerCase();this.f.push(r=>String(r[k]??'').toLowerCase().includes(s));return this}
  or(str){const gs=[...str.matchAll(/and\(([^)]*)\)/g)].map(m=>m[1].split(',').map(c=>{const [k,,...v]=c.split('.');return [k,v.join('.')]}));
    this.f.push(r=>gs.some(g=>g.every(([k,v])=>String(r[k])===v)));return this}
  order(c,o){this.ord=[c,!(o&&o.ascending===false)];return this}
  limit(n){this.lim=n;return this}
  single(){this.mode='single';return this}
  maybeSingle(){this.mode='maybe';return this}
  then(a,b){return Promise.resolve().then(async()=>{try{const r=this._run();flush();const er=S.settle&&await S.settle();if(er)return {data:null,error:{message:er}};return r}catch(e){EV=[];return {data:null,error:{message:e.message}}}}).then(a,b)}
  _run(){
    const d=load(),me=uid(),t=this.t,T=d[t];if(!T||t==='users')throw new Error('Tabel tidak tersedia');
    const pass=r=>this.f.every(f=>f(r));let out;
    if(this.op==='insert'||this.op==='upsert'){out=[];
      for(const r0 of this.rows){let row={...r0};const pk=PK[t];
        if(this.op==='upsert'&&pk){const ex=T.find(r=>pk.every(k=>r[k]===row[k]));
          if(ex){if(!canWr(t,ex,me,d)||(t==='chat_settings'&&!pinOk(d,{...ex,...row},me,ex)))throw RLS();const o={...ex};Object.assign(ex,row);ev(t,'UPDATE',ex,o);out.push(ex);continue}}
        row={...(DEF[t]?DEF[t]():{}),...row};if(!canIns(d,t,row,me))throw RLS();T.push(row);ev(t,'INSERT',row);out.push(row)}
      save(d)}
    else if(this.op==='update'){out=T.filter(r=>vis(d,t,r,me)&&canWr(t,r,me,d)&&pass(r));
      const obj=t==='profiles'?(({user_code,verified,badge,country,id,...x})=>x)(this.obj):this.obj;
      out.forEach(r=>{if(t==='chat_settings'&&!pinOk(d,{...r,...obj},me,r))throw RLS();const o={...r};Object.assign(r,obj);
        if(t==='profiles'){if(!/^[a-z0-9_.]{3,20}$/.test(r.username)||T.some(x=>x.id!==r.id&&x.username===r.username)){Object.assign(r,o);throw new Error('duplicate key value violates unique constraint')}}
        ev(t,'UPDATE',r,o)});save(d)}
    else if(this.op==='delete'){out=T.filter(r=>vis(d,t,r,me)&&canWr(t,r,me,d)&&pass(r));d[t]=T.filter(r=>!out.includes(r));out.forEach(r=>ev(t,'DELETE',null,r));save(d)}
    else{out=T.filter(r=>vis(d,t,r,me)&&pass(r));
      if(this.ord){const [c,asc]=this.ord;out=[...out].sort((a,b)=>(a[c]>b[c]?1:a[c]<b[c]?-1:0)*(asc?1:-1))}
      if(this.lim!=null)out=out.slice(0,this.lim);
      if(t==='profiles')out=out.map(r=>ovl(d,r));
      if(this.cols.includes('groups(')){out=out.map(r=>{const g=d.groups.find(x=>x.id===r.group_id);return {...r,groups:g&&mem(d,g.id,me)?g:null}})}}
    if(!(this.op==='select'||this.ret))return {data:null,error:null};
    if(this.mode==='single'){if(out.length!==1)return {data:null,error:{message:'JSON object requested, multiple (or no) rows returned'}};return {data:out[0],error:null}}
    if(this.mode==='maybe')return {data:out[0]||null,error:null};
    return {data:out,error:null}}
}

/* ---- RPC (padanan fungsi SQL di schema.sql) ---- */
function notify(d,u,kind,body){const n={id:rnd(),user_id:u,kind,body,read:false,created_at:now()};d.notifications.push(n);ev('notifications','INSERT',n)}
function addM(d,g,u,role){const m={group_id:g,user_id:u,role:role||'member',joined_at:now()};d.group_members.push(m);ev('group_members','INSERT',m)}
function setM(d,g,u,role){const m=d.group_members.find(x=>x.group_id===g&&x.user_id===u);const o={...m};m.role=role;ev('group_members','UPDATE',m,o)}
function delM(d,g,u){const m=d.group_members.find(x=>x.group_id===g&&x.user_id===u);d.group_members=d.group_members.filter(x=>x!==m);ev('group_members','DELETE',null,m)}
function resolveG(d,q){const s=String(q).trim();let g=d.groups.find(x=>x.id===s.toUpperCase());
  if(!g){const i=d.group_invites.find(i=>i.code===s&&i.active);if(i)g=d.groups.find(x=>x.id===i.group_id)}return g}
function needAdm(d,g,u){if(!adm(d,g,u))throw new Error('Hanya admin')}
const RPC={
 username_available:(d,u,a)=>!reservedName(String(a.u).toLowerCase())&&!d.profiles.some(p=>p.username===String(a.u).toLowerCase()),
 group_create(d,u,a){if(!u)throw new Error('Belum login');if(!String(a.p_name||'').trim())throw new Error('Nama grup wajib diisi');
   const id=S.groupId(d);const g={id,name:a.p_name.trim(),description:a.p_desc||'',avatar_url:null,owner_id:u,is_global:false,send_perm:'all',edit_perm:'admins',add_perm:'admins',approval:false,created_at:now()};
   d.groups.push(g);ev('groups','INSERT',g);addM(d,id,u,'owner');
   (a.p_members||[]).forEach(m=>{if(m!==u&&!mem(d,id,m)){addM(d,id,m);notify(d,m,'group_invite','Kamu ditambahkan ke grup '+g.name)}});
   d.group_invites.push({code:code8(),group_id:id,active:true,created_by:u,created_at:now()});return id},
 group_preview(d,u,a){const g=resolveG(d,a.q);if(!g)return [];return [{id:g.id,name:g.name,description:g.description,avatar_url:g.avatar_url,members:d.group_members.filter(m=>m.group_id===g.id&&m.role!=='pending').length,approval:g.approval,my_role:roleOf(d,g.id,u)||null}]},
 group_join(d,u,a){const g=resolveG(d,a.q);if(!g)throw new Error('Grup tidak ditemukan atau link tidak aktif');const cur=roleOf(d,g.id,u);
   if(cur&&cur!=='pending')return 'already:'+g.id;if(cur==='pending')return 'pending:'+g.id;
   const admins=d.group_members.filter(m=>m.group_id===g.id&&(m.role==='owner'||m.role==='admin')&&m.user_id!==u);
   if(g.approval){addM(d,g.id,u,'pending');admins.forEach(m=>notify(d,m.user_id,'join_request','Ada permintaan bergabung di '+g.name));return 'pending:'+g.id}
   addM(d,g.id,u);admins.forEach(m=>notify(d,m.user_id,'member_joined','Anggota baru di '+g.name));return 'joined:'+g.id},
 group_approve(d,u,a){needAdm(d,a.g,u);if(a.ok){if(roleOf(d,a.g,a.u)==='pending'){setM(d,a.g,a.u,'member');notify(d,a.u,'approved','Permintaan bergabung disetujui')}}else if(roleOf(d,a.g,a.u)==='pending')delM(d,a.g,a.u)},
 group_set_role(d,u,a){needAdm(d,a.g,u);if(!['admin','member'].includes(a.r))throw new Error('Peran tidak valid');const tr=roleOf(d,a.g,a.u),mr=roleOf(d,a.g,u);
   if(!tr||tr==='owner'||tr==='pending')throw new Error('Target tidak valid');if(a.r==='member'&&tr==='admin'&&mr!=='owner')throw new Error('Hanya admin utama yang dapat mencabut admin');
   setM(d,a.g,a.u,a.r);notify(d,a.u,'role',a.r==='admin'?'Kamu diangkat menjadi admin':'Status admin dicabut')},
 group_kick(d,u,a){needAdm(d,a.g,u);const tr=roleOf(d,a.g,a.u),mr=roleOf(d,a.g,u);if(!tr||tr==='owner')throw new Error('Tidak dapat mengeluarkan admin utama');
   if(tr==='admin'&&mr!=='owner')throw new Error('Hanya admin utama yang dapat mengeluarkan admin');delM(d,a.g,a.u);notify(d,a.u,'kicked','Kamu dikeluarkan dari sebuah grup')},
 group_add(d,u,a){const g=d.groups.find(x=>x.id===a.g);if(!g||!(adm(d,a.g,u)||(mem(d,a.g,u)&&g.add_perm==='all')))throw new Error('Tidak diizinkan menambah anggota');
   if(d.blocks.some(b=>b.blocker===a.u&&b.blocked===u))throw new Error('Pengguna tidak dapat ditambahkan');if(!roleOf(d,a.g,a.u)){addM(d,a.g,a.u);notify(d,a.u,'group_invite','Kamu ditambahkan ke grup')}},
 group_update_info(d,u,a){const g=d.groups.find(x=>x.id===a.g);if(!g||!(adm(d,a.g,u)||(mem(d,a.g,u)&&g.edit_perm==='all')))throw new Error('Tidak diizinkan mengubah info grup');
   const o={...g};if(String(a.p_name||'').trim())g.name=a.p_name.trim();if(a.p_desc!=null)g.description=a.p_desc;if(a.p_avatar)g.avatar_url=a.p_avatar;ev('groups','UPDATE',g,o)},
 group_update_settings(d,u,a){needAdm(d,a.g,u);const g=d.groups.find(x=>x.id===a.g),o={...g};Object.assign(g,{send_perm:a.p_send,edit_perm:a.p_edit,add_perm:a.p_add,approval:!!a.p_approval});ev('groups','UPDATE',g,o)},
 group_leave(d,u,a){if(a.g==='GRP000001')throw new Error('Grup Global tidak dapat ditinggalkan');const mr=roleOf(d,a.g,u);
   if(mr==='owner'&&d.group_members.some(m=>m.group_id===a.g&&m.user_id!==u&&m.role!=='pending'))throw new Error('Alihkan kepemilikan terlebih dahulu');
   delM(d,a.g,u);if(!d.group_members.some(m=>m.group_id===a.g))RPC._rm(d,a.g)},
 _rm(d,g){const G=d.groups.find(x=>x.id===g);if(!G)return;d.group_members.filter(m=>m.group_id===g).forEach(m=>ev('group_members','DELETE',null,m));
   d.group_members=d.group_members.filter(m=>m.group_id!==g);d.group_invites=d.group_invites.filter(i=>i.group_id!==g);d.messages=d.messages.filter(m=>m.group_id!==g);d.groups=d.groups.filter(x=>x.id!==g);ev('groups','DELETE',null,G)},
 group_transfer(d,u,a){if(roleOf(d,a.g,u)!=='owner')throw new Error('Hanya admin utama');const tr=roleOf(d,a.g,a.u);if(tr!=='admin'&&tr!=='member')throw new Error('Target bukan anggota');
   setM(d,a.g,u,'admin');setM(d,a.g,a.u,'owner');const g=d.groups.find(x=>x.id===a.g),o={...g};g.owner_id=a.u;ev('groups','UPDATE',g,o);notify(d,a.u,'role','Kamu menjadi admin utama grup')},
 group_delete(d,u,a){if(roleOf(d,a.g,u)!=='owner')throw new Error('Hanya admin utama');if(d.groups.find(x=>x.id===a.g)?.is_global)throw new Error('Grup Global tidak dapat dihapus');RPC._rm(d,a.g)},
 group_invite_new(d,u,a){needAdm(d,a.g,u);d.group_invites.forEach(i=>{if(i.group_id===a.g)i.active=false});const c=code8();d.group_invites.push({code:c,group_id:a.g,active:true,created_by:u,created_at:now()});return c},
 group_invite_revoke(d,u,a){needAdm(d,a.g,u);d.group_invites.forEach(i=>{if(i.group_id===a.g)i.active=false})},
 mark_delivered(d,u){d.messages.forEach(m=>{if(m.recipient_id===u&&m.status==='sent'){const o={...m};m.status='delivered';ev('messages','UPDATE',m,o)}})},
 mark_read(d,u,a){d.messages.forEach(m=>{if(m.recipient_id===u&&m.sender_id===a.other&&m.status!=='read'){const o={...m};m.status='read';ev('messages','UPDATE',m,o)}})},
 set_badge(d,u,a){if(!(admOf(u)&&admOf(u).role==='owner'))throw new Error('Hanya Owner yang dapat mengatur centang verifikasi');const p=d.profiles.find(x=>x.id===a.uid);if(!p)throw new Error('Pengguna tidak ditemukan');const c=a.color||null;if(c&&!BADGES.includes(c))throw new Error('Warna centang tidak valid');const o={...p};const bw=d.badges.find(x=>x.user_id===a.uid);if(bw){bw.color=c;bw.set_by=u;bw.set_at=now()}else d.badges.push({user_id:a.uid,color:c,set_by:u,set_at:now()});p.badge=c;p.verified=!!c;ev('profiles','UPDATE',p,o);return c},
 _cm(d,c,u,role){const m={community_id:c,user_id:u,role:role||'member',joined_at:now()};d.community_members.push(m);ev('community_members','INSERT',m);return m},
 _cdel(d,c){const C=d.communities.find(x=>x.id===c);if(!C)return;d.community_members.filter(m=>m.community_id===c).forEach(m=>ev('community_members','DELETE',null,m));
   d.community_members=d.community_members.filter(m=>m.community_id!==c);d.community_groups=d.community_groups.filter(x=>x.community_id!==c);d.community_invites=d.community_invites.filter(x=>x.community_id!==c);
   d.community_posts.filter(p=>p.community_id===c).forEach(p=>ev('community_posts','DELETE',null,p));d.community_posts=d.community_posts.filter(p=>p.community_id!==c);d.communities=d.communities.filter(x=>x!==C);ev('communities','DELETE',null,C)},
 community_create(d,u,a){if(!u)throw new Error('Belum login');const n=String(a.name||'').trim();if(!n)throw new Error('Nama komunitas wajib diisi');if(n.length>60)throw new Error('Nama maksimal 60 karakter');
   const c={id:rnd(),name:n,description:String(a.desc||'').slice(0,500),rules:String(a.rules||'').slice(0,1500),avatar_url:null,owner_id:u,created_at:now()};
   d.communities.push(c);ev('communities','INSERT',c);RPC._cm(d,c.id,u,'owner');d.community_invites.push({code:'KM'+code8(),community_id:c.id,active:true,created_by:u,created_at:now()});return c.id},
 community_update(d,u,a){if(!cadm(d,a.c,u))throw new Error('Hanya admin komunitas');const c=d.communities.find(x=>x.id===a.c),o={...c};if(String(a.name||'').trim())c.name=String(a.name).trim().slice(0,60);if(a.desc!=null)c.description=String(a.desc).slice(0,500);if(a.rules!=null)c.rules=String(a.rules).slice(0,1500);if(a.avatar)c.avatar_url=a.avatar;ev('communities','UPDATE',c,o)},
 community_post(d,u,a){if(!cadm(d,a.c,u))throw new Error('Hanya admin komunitas yang dapat membuat pengumuman');const k=a.kind||'text';if(!['text','image','video','file','link'].includes(k))throw new Error('Jenis pengumuman tidak valid');const b=String(a.body||'');if(b.length>4000)throw new Error('Teks terlalu panjang');if(!b.trim()&&!a.media_url)throw new Error('Pengumuman kosong');
   const p={id:rnd(),community_id:a.c,author_id:u,kind:k,body:b,media_url:a.media_url||null,media_name:a.media_name||null,created_at:now()};d.community_posts.push(p);ev('community_posts','INSERT',p);
   const c=d.communities.find(x=>x.id===a.c);d.community_members.filter(m=>m.community_id===a.c&&m.user_id!==u).forEach(m=>notify(d,m.user_id,'community_post','Pengumuman baru di '+c.name));return p.id},
 community_post_delete(d,u,a){const p=d.community_posts.find(x=>x.id===a.id);if(!p)return;if(!cadm(d,p.community_id,u))throw new Error('Tidak diizinkan');d.community_posts=d.community_posts.filter(x=>x!==p);ev('community_posts','DELETE',null,p)},
 community_add_group(d,u,a){if(!cadm(d,a.c,u))throw new Error('Hanya admin komunitas');if(!adm(d,a.g,u))throw new Error('Kamu harus admin grup tersebut');if(d.groups.find(x=>x.id===a.g)?.is_global)throw new Error('Grup Global tidak dapat ditambahkan');
   if(d.community_groups.some(x=>x.group_id===a.g))throw new Error('Grup sudah ada di sebuah komunitas');const r={community_id:a.c,group_id:a.g,added_by:u,added_at:now()};d.community_groups.push(r);ev('community_groups','INSERT',r)},
 community_remove_group(d,u,a){if(!cadm(d,a.c,u))throw new Error('Hanya admin komunitas');const r=d.community_groups.find(x=>x.community_id===a.c&&x.group_id===a.g);if(!r)return;d.community_groups=d.community_groups.filter(x=>x!==r);ev('community_groups','DELETE',null,r)},
 community_create_group(d,u,a){if(!cadm(d,a.c,u))throw new Error('Hanya admin komunitas');const id=RPC.group_create(d,u,{p_name:a.name,p_desc:a.desc||'',p_members:[]});const r={community_id:a.c,group_id:id,added_by:u,added_at:now()};d.community_groups.push(r);ev('community_groups','INSERT',r);return id},
 community_join_group(d,u,a){if(!cmem(d,a.c,u))throw new Error('Kamu bukan anggota komunitas');if(!d.community_groups.some(x=>x.community_id===a.c&&x.group_id===a.g))throw new Error('Grup bukan bagian komunitas');if(!roleOf(d,a.g,u))addM(d,a.g,u);return a.g},
 community_view(d,u,a){if(!cmem(d,a.c,u))throw new Error('Kamu bukan anggota komunitas');
   return {members:d.community_members.filter(m=>m.community_id===a.c).length,groups:d.community_groups.filter(x=>x.community_id===a.c).map(x=>{const g=d.groups.find(y=>y.id===x.group_id);return g?{id:g.id,name:g.name,avatar_url:g.avatar_url,members:d.group_members.filter(m=>m.group_id===g.id&&m.role!=='pending').length,joined:!!roleOf(d,g.id,u)&&roleOf(d,g.id,u)!=='pending'}:null}).filter(Boolean)}},
 community_invite_new(d,u,a){if(!cadm(d,a.c,u))throw new Error('Hanya admin komunitas');d.community_invites.forEach(i=>{if(i.community_id===a.c)i.active=false});const c='KM'+code8();d.community_invites.push({code:c,community_id:a.c,active:true,created_by:u,created_at:now()});return c},
 community_invite_revoke(d,u,a){if(!cadm(d,a.c,u))throw new Error('Hanya admin komunitas');d.community_invites.forEach(i=>{if(i.community_id===a.c)i.active=false})},
 community_preview(d,u,a){const i=d.community_invites.find(x=>x.code===String(a.q||'').trim()&&x.active);if(!i)return [];const c=d.communities.find(x=>x.id===i.community_id);if(!c)return [];
   return [{id:c.id,name:c.name,description:c.description,avatar_url:c.avatar_url,members:d.community_members.filter(m=>m.community_id===c.id).length,my_role:crole(d,c.id,u)||null}]},
 community_join(d,u,a){if(!u)throw new Error('Belum login');const i=d.community_invites.find(x=>x.code===String(a.q||'').trim()&&x.active);if(!i)throw new Error('Tautan komunitas tidak ditemukan atau sudah tidak aktif');const c=d.communities.find(x=>x.id===i.community_id);
   if(cmem(d,c.id,u))return 'already:'+c.id;RPC._cm(d,c.id,u,'member');notify(d,c.owner_id,'community_join','Anggota baru di '+c.name);return 'joined:'+c.id},
 community_set_role(d,u,a){if(!cadm(d,a.c,u))throw new Error('Hanya admin komunitas');const tr=crole(d,a.c,a.u),mr=crole(d,a.c,u);if(!tr||tr==='owner')throw new Error('Target tidak valid');if(!['admin','member'].includes(a.r))throw new Error('Peran tidak valid');
   if(a.r==='member'&&tr==='admin'&&mr!=='owner')throw new Error('Hanya pemilik yang dapat mencabut admin');const m=cmem(d,a.c,a.u),o={...m};m.role=a.r;ev('community_members','UPDATE',m,o);notify(d,a.u,'role',a.r==='admin'?'Kamu diangkat menjadi admin komunitas':'Status admin komunitas dicabut')},
 community_kick(d,u,a){if(!cadm(d,a.c,u))throw new Error('Hanya admin komunitas');const tr=crole(d,a.c,a.u),mr=crole(d,a.c,u);if(!tr||tr==='owner')throw new Error('Tidak dapat mengeluarkan pemilik');if(tr==='admin'&&mr!=='owner')throw new Error('Hanya pemilik yang dapat mengeluarkan admin');
   const m=cmem(d,a.c,a.u);d.community_members=d.community_members.filter(x=>x!==m);ev('community_members','DELETE',null,m);notify(d,a.u,'kicked','Kamu dikeluarkan dari sebuah komunitas')},
 community_transfer(d,u,a){if(crole(d,a.c,u)!=='owner')throw new Error('Hanya pemilik komunitas');if(!cmem(d,a.c,a.u)||a.u===u)throw new Error('Target bukan anggota');const C=d.communities.find(x=>x.id===a.c),o={...C};
   const me_=cmem(d,a.c,u),t=cmem(d,a.c,a.u),om={...me_},ot={...t};me_.role='admin';t.role='owner';C.owner_id=a.u;ev('community_members','UPDATE',me_,om);ev('community_members','UPDATE',t,ot);ev('communities','UPDATE',C,o);notify(d,a.u,'role','Kamu menjadi pemilik komunitas')},
 community_leave(d,u,a){const mr=crole(d,a.c,u);if(!mr)return;const others=d.community_members.some(m=>m.community_id===a.c&&m.user_id!==u);if(mr==='owner'&&others)throw new Error('Alihkan kepemilikan terlebih dahulu');
   const m=cmem(d,a.c,u);d.community_members=d.community_members.filter(x=>x!==m);ev('community_members','DELETE',null,m);if(!others)RPC._cdel(d,a.c)},
 community_delete(d,u,a){if(crole(d,a.c,u)!=='owner')throw new Error('Hanya pemilik komunitas');RPC._cdel(d,a.c)},
 _chdel(d,c){const C=chOf(d,c);if(!C)return;d.channel_posts.filter(p=>p.channel_id===c).forEach(p=>ev('channel_posts','DELETE',null,p));d.channel_posts=d.channel_posts.filter(p=>p.channel_id!==c);
   d.channel_admins.filter(x=>x.channel_id===c).forEach(x=>ev('channel_admins','DELETE',null,x));d.channel_admins=d.channel_admins.filter(x=>x.channel_id!==c);
   d.channel_followers.filter(x=>x.channel_id===c).forEach(x=>ev('channel_followers','DELETE',null,x));d.channel_followers=d.channel_followers.filter(x=>x.channel_id!==c);
   d.channel_admin_links=d.channel_admin_links.filter(x=>x.channel_id!==c);d.channels=d.channels.filter(x=>x!==C);ev('channels','DELETE',null,C)},
 channel_create(d,u,a){if(!u)throw new Error('Belum login');const n=String(a.name||'').trim();if(!n)throw new Error('Nama saluran wajib diisi');if(n.length>60)throw new Error('Nama maksimal 60 karakter');
   const c={id:rnd(),name:n,description:String(a.desc||'').slice(0,500),avatar_url:null,owner_id:u,code:'SL'+code8(),created_at:now()};d.channels.push(c);ev('channels','INSERT',c);return c.id},
 channel_update(d,u,a){if(!chMgr(d,a.c,u))throw new Error('Hanya pemilik atau admin saluran');const c=chOf(d,a.c),o={...c};if(String(a.name||'').trim())c.name=String(a.name).trim().slice(0,60);if(a.desc!=null)c.description=String(a.desc).slice(0,500);if(a.avatar)c.avatar_url=a.avatar;ev('channels','UPDATE',c,o)},
 channel_preview(d,u,a){const q=String(a.q||'').trim();const c=d.channels.find(x=>x.code===q);if(!c)return [];return [{id:c.id,name:c.name,description:c.description,avatar_url:c.avatar_url,followers:d.channel_followers.filter(f=>f.channel_id===c.id).length,role:chRole(d,c.id,u)}]},
 channel_follow(d,u,a){if(!u)throw new Error('Belum login');const c=d.channels.find(x=>x.code===String(a.q||'').trim());if(!c)throw new Error('Saluran tidak ditemukan');const ro=chRole(d,c.id,u);
   if(ro==='owner'||ro==='admin')throw new Error('Kamu sudah mengelola saluran ini');if(ro==='follower')return 'already:'+c.id;const f={channel_id:c.id,user_id:u,followed_at:now()};d.channel_followers.push(f);ev('channel_followers','INSERT',f);return 'followed:'+c.id},
 channel_unfollow(d,u,a){const f=d.channel_followers.find(x=>x.channel_id===a.c&&x.user_id===u);if(!f)return;d.channel_followers=d.channel_followers.filter(x=>x!==f);ev('channel_followers','DELETE',null,f)},
 channel_stats(d,u,a){const ro=chRole(d,a.c,u);if(!ro)throw new Error('Kamu tidak punya akses ke saluran ini');return {followers:d.channel_followers.filter(f=>f.channel_id===a.c).length,role:ro}},
 channel_friends(d,u,a){if(chRole(d,a.c,u)!=='follower')throw new Error('Hanya pengikut yang dapat melihat teman yang ikut mengikuti');
   return d.channel_followers.filter(f=>f.channel_id===a.c&&f.user_id!==u&&mutual(d,u,f.user_id)).map(f=>{const p=prof(d,f.user_id);return {id:p.id,username:p.username,avatar_url:p.avatar_url,badge:badgeOf(d,p.id),verified:!!badgeOf(d,p.id)}})},
 channel_post(d,u,a){if(!chMgr(d,a.c,u))throw new Error('Hanya pemilik atau admin saluran yang dapat membuat postingan');const k=a.kind||'text';if(!['text','image','video','file','link'].includes(k))throw new Error('Jenis postingan tidak valid');const b=String(a.body||'');if(b.length>4000)throw new Error('Teks terlalu panjang');if(!b.trim()&&!a.media_url)throw new Error('Postingan kosong');
   const p={id:rnd(),channel_id:a.c,author_id:u,kind:k,body:b,media_url:a.media_url||null,media_name:a.media_name||null,created_at:now()};d.channel_posts.push(p);ev('channel_posts','INSERT',p);
   const c=chOf(d,a.c);d.channel_followers.filter(f=>f.channel_id===a.c).forEach(f=>notify(d,f.user_id,'channel_post','Postingan baru di '+c.name));return p.id},
 channel_post_delete(d,u,a){const p=d.channel_posts.find(x=>x.id===a.id);if(!p)return;const ro=chRole(d,p.channel_id,u);if(!(ro==='owner'||(ro==='admin'&&p.author_id===u)))throw new Error('Tidak diizinkan menghapus postingan ini');d.channel_posts=d.channel_posts.filter(x=>x!==p);ev('channel_posts','DELETE',null,p)},
 channel_admin_link_new(d,u,a){if(chRole(d,a.c,u)!=='owner')throw new Error('Hanya pemilik saluran yang dapat membuat tautan admin');const l={code:'AD'+code8()+code8(),channel_id:a.c,created_by:u,created_at:now(),used_by:null,used_at:null,revoked:false};d.channel_admin_links.push(l);ev('channel_admin_links','INSERT',l);return l.code},
 channel_admin_link_info(d,u,a){if(!u)throw new Error('Belum login');const l=d.channel_admin_links.find(x=>x.code===String(a.q||'').trim());if(!l||l.used_by||l.revoked)return {valid:false};const c=chOf(d,l.channel_id);if(!c)return {valid:false};return {valid:true,id:c.id,name:c.name,avatar_url:c.avatar_url,role:chRole(d,c.id,u)}},
 channel_admin_link_use(d,u,a){if(!u)throw new Error('Silakan login terlebih dahulu');const l=d.channel_admin_links.find(x=>x.code===String(a.q||'').trim());if(!l||l.used_by||l.revoked)throw new Error('Tautan admin tidak valid atau sudah dipakai');const c=chOf(d,l.channel_id);if(!c)throw new Error('Saluran tidak ditemukan');
   const ro=chRole(d,c.id,u);if(ro==='owner')throw new Error('Kamu adalah pemilik saluran ini');if(ro==='admin')throw new Error('Kamu sudah menjadi admin saluran ini');
   const o={...l};l.used_by=u;l.used_at=now();ev('channel_admin_links','UPDATE',l,o);d.channel_followers=d.channel_followers.filter(f=>{const x=f.channel_id===c.id&&f.user_id===u;if(x)ev('channel_followers','DELETE',null,f);return !x});
   const ad={channel_id:c.id,user_id:u,added_by:l.created_by,added_at:now()};d.channel_admins.push(ad);ev('channel_admins','INSERT',ad);notify(d,c.owner_id,'channel_admin','Admin baru di saluran '+c.name);return c.id},
 channel_admin_link_revoke(d,u,a){const l=d.channel_admin_links.find(x=>x.code===a.code);if(!l||chRole(d,l.channel_id,u)!=='owner')throw new Error('Tidak diizinkan');const o={...l};l.revoked=true;ev('channel_admin_links','UPDATE',l,o)},
 channel_admin_remove(d,u,a){if(chRole(d,a.c,u)!=='owner')throw new Error('Hanya pemilik saluran');const x=d.channel_admins.find(y=>y.channel_id===a.c&&y.user_id===a.u);if(!x)return;d.channel_admins=d.channel_admins.filter(y=>y!==x);ev('channel_admins','DELETE',null,x);notify(d,a.u,'role','Status admin saluran dicabut')},
 channel_admin_leave(d,u,a){const x=d.channel_admins.find(y=>y.channel_id===a.c&&y.user_id===u);if(!x)return;d.channel_admins=d.channel_admins.filter(y=>y!==x);ev('channel_admins','DELETE',null,x)},
 channel_delete(d,u,a){if(chRole(d,a.c,u)!=='owner')throw new Error('Hanya pemilik saluran');RPC._chdel(d,a.c)},
 find_user(d,u,a){if(!u)throw new Error('Belum login');const q=String(a.code||'').trim().toUpperCase();if(!q)return [];
   return d.profiles.filter(p=>String(p.user_code||'').toUpperCase()===q&&p.id!==u).map(p=>({id:p.id,username:p.username,user_code:p.user_code,avatar_url:p.avatar_url,badge:badgeOf(d,p.id),verified:!!badgeOf(d,p.id),country:p.country}))},
 contact_request(d,u,a){if(!u)throw new Error('Belum login');const to=a.to,t=d.profiles.find(p=>p.id===to),me_=d.profiles.find(p=>p.id===u);
   if(!t)throw new Error('Pengguna tidak ditemukan');if(to===u)throw new Error('Tidak dapat menambahkan diri sendiri');
   if(d.blocks.some(b=>(b.blocker===to&&b.blocked===u)||(b.blocker===u&&b.blocked===to)))throw new Error('Pengguna tidak dapat ditambahkan');
   const pair=r=>(r.from_id===u&&r.to_id===to)||(r.from_id===to&&r.to_id===u);
   if(d.contact_requests.some(r=>pair(r)&&r.status==='accepted'))throw new Error('Kalian sudah berteman');
   if(d.contact_requests.some(r=>r.from_id===u&&r.to_id===to&&r.status==='pending'))throw new Error('Permintaan sudah terkirim');
   const inc=d.contact_requests.find(r=>r.from_id===to&&r.to_id===u&&r.status==='pending');if(inc){RPC._acc(d,inc);return 'accepted'}
   d.contact_requests.filter(r=>pair(r)&&r.status==='rejected').forEach(r=>{d.contact_requests=d.contact_requests.filter(x=>x!==r);ev('contact_requests','DELETE',null,r)});
   const r={id:rnd(),from_id:u,to_id:to,status:'pending',created_at:now()};d.contact_requests.push(r);ev('contact_requests','INSERT',r);
   notify(d,to,'contact_request','@'+me_.username+' mengirim permintaan pertemanan');return 'sent'},
 _acc(d,r){const o={...r};r.status='accepted';r.responded_at=now();ev('contact_requests','UPDATE',r,o);
   [[r.from_id,r.to_id],[r.to_id,r.from_id]].forEach(([a,b])=>{if(!d.contacts.some(c=>c.owner===a&&c.contact_id===b)){const c={owner:a,contact_id:b,alias:null};d.contacts.push(c);ev('contacts','INSERT',c)}});
   const t=d.profiles.find(p=>p.id===r.to_id);notify(d,r.from_id,'contact_accept','@'+(t?t.username:'pengguna')+' menerima permintaan pertemananmu')},
 respond_contact(d,u,a){const r=d.contact_requests.find(x=>x.id===a.id&&x.to_id===u&&x.status==='pending');if(!r)throw new Error('Permintaan tidak ditemukan');
   if(a.ok)RPC._acc(d,r);else{const o={...r};r.status='rejected';r.responded_at=now();ev('contact_requests','UPDATE',r,o)}},
 cancel_contact_request(d,u,a){const r=d.contact_requests.find(x=>x.id===a.id&&x.from_id===u&&x.status==='pending');if(!r)throw new Error('Permintaan tidak ditemukan');
   d.contact_requests=d.contact_requests.filter(x=>x!==r);ev('contact_requests','DELETE',null,r)},
 remove_contact(d,u,a){const c=d.contacts.filter(x=>x.owner===u&&x.contact_id===a.other);d.contacts=d.contacts.filter(x=>!c.includes(x));c.forEach(x=>ev('contacts','DELETE',null,x));
   d.contact_requests.filter(r=>r.status==='accepted'&&((r.from_id===u&&r.to_id===a.other)||(r.to_id===u&&r.from_id===a.other))).forEach(r=>{d.contact_requests=d.contact_requests.filter(x=>x!==r);ev('contact_requests','DELETE',null,r)})},
 edit_message(d,u,a){const m=d.messages.find(x=>x.id===a.mid&&x.sender_id===u&&x.kind==='text'&&!x.deleted);const b=String(a.newbody||'');if(m&&b.length<=4000){const o={...m};m.body=b;m.edited=true;ev('messages','UPDATE',m,o)}},
 purge_expired(d,u){const n=Date.now();const gone=d.messages.filter(m=>m.expires_at&&new Date(m.expires_at)<=n&&vis({...d,messages:[]},'messages',{...m,expires_at:null},u));d.messages=d.messages.filter(m=>!gone.includes(m));gone.forEach(m=>ev('messages','DELETE',null,m))},
 delete_message(d,u,a){const m=d.messages.find(x=>x.id===a.mid&&(x.sender_id===u||(x.group_id&&adm(d,x.group_id,u))));if(m){const o={...m};m.deleted=true;m.body='';m.media_url=null;ev('messages','UPDATE',m,o)}}
};
const rpc=(fn,args)=>({then(a,b){return Promise.resolve().then(async()=>{try{if(!RPC[fn]||fn[0]==='_')throw new Error('Fungsi tidak ada');const d=load();const r=RPC[fn](d,uid(),args||{});save(d);flush();const er=S.settle&&await S.settle();if(er)return {data:null,error:{message:er}};return {data:r===undefined?null:r,error:null}}catch(e){EV=[];return {data:null,error:{message:e.message}}}}).then(a,b)}});


function channel(name){const ch={name,_l:[],
  on(type,cfg,cb){const l={name,cb,live:false,event:cfg.event};if(type==='postgres_changes'){l.pg=true;l.table=cfg.table}else l.bcast=true;ch._l.push(l);L.push(l);return ch},
  subscribe(cb){ch._l.forEach(l=>l.live=true);setTimeout(()=>cb&&cb('SUBSCRIBED'),0);return ch},
  send(m){S.post({k:'b',name,event:m.event,payload:m.payload});return Promise.resolve('ok')},
  _x(){ch._l.forEach(l=>{l.live=false;const i=L.indexOf(l);if(i>=0)L.splice(i,1)})}};return ch}

return {from:t=>new B(t),rpc,channel,removeChannel:c=>c&&c._x(),mkProfile,flush,ev,remote:x=>local(x),RPC};
}

const hexs=u8=>[...new Uint8Array(u8)].map(x=>x.toString(16).padStart(2,'0')).join('');
async function hashPw(pw,salt){const k=await crypto.subtle.importKey('raw',new TextEncoder().encode(pw),'PBKDF2',false,['deriveBits']);
  return hexs(await crypto.subtle.deriveBits({name:'PBKDF2',hash:'SHA-256',salt:new TextEncoder().encode(salt),iterations:100000},k,256))}
function makeAccounts(env){
  const S=env.S,eng=env.eng,SKEY=env.key;
  const unOf=email=>String(email||'').split('@')[0].toLowerCase();
  const sess=()=>({user:{id:S.cur,email:'live'}});
  const persist=u=>{try{(env.store||localStorage).setItem(SKEY,JSON.stringify({id:u.id,h:u.hash.slice(0,24)}))}catch{}};
  const me=()=>S.cur?env.D().profiles.find(p=>p.id===S.cur)||null:null;
  async function seedAdmin(){const D=env.D();let ch=false;
    for(const a of ADMS){
      let u=D.users.find(x=>x.id===a.id)||D.users.find(x=>x.username===a.user);
      if(u){ // migrasi nama lama (aliyazgochat.id -> gramchat.id)
        if(u.username!==a.user){u.username=a.user;ch=true}
        const p=D.profiles.find(x=>x.id===u.id);if(p&&(p.username!==a.user||p.user_code!==a.code||!p.verified||p.badge===undefined)){p.username=a.user;p.user_code=a.code;p.verified=true;if(p.badge===undefined)p.badge=a.badge;ch=true}
        if(!p){eng.mkProfile(D,u.id,a.user,true,'ID');ch=true}
        continue}
      const salt=hexs(crypto.getRandomValues(new Uint8Array(16))),hash=await hashPw('admin123',salt);
      D.users.push({id:a.id,username:a.user,salt,hash,created_at:new Date().toISOString()});
      if(!D.profiles.some(p=>p.id===a.id))eng.mkProfile(D,a.id,a.user,true,'ID');ch=true}
    if(!ch)return;env.save(D);if(env.settle)await env.settle()}
  const auth={
    async signUp({email,password,options}){const D=env.D();const un=String(options?.data?.username||unOf(email)).toLowerCase();const ct=String(options?.data?.country||'ID').toUpperCase().slice(0,2);
      if(!/^[a-z0-9_.]{3,20}$/.test(un)||reservedName(un)||D.users.some(u=>u.username===un)||D.profiles.some(p=>p.username===un))return {data:{user:null,session:null},error:{message:'User already registered'}};
      const salt=hexs(crypto.getRandomValues(new Uint8Array(16))),hash=await hashPw(password,salt);
      const D2=env.D();if(D2.users.some(u=>u.username===un))return {data:{user:null,session:null},error:{message:'User already registered'}};
      const id=crypto.randomUUID(),u={id,username:un,salt,hash,created_at:new Date().toISOString()};
      D2.users.push(u);S.cur=id;eng.mkProfile(D2,id,un,false,ct);env.save(D2);eng.flush();const er=env.settle?await env.settle():null;
      if(er){S.cur=null;return {data:{user:null,session:null},error:{message:er}}}
      persist(u);return {data:{user:sess().user,session:sess()},error:null}},
    async signInWithPassword({email,password}){const D=env.D();const u=D.users.find(x=>x.username===unOf(email));
      if(!u||await hashPw(password,u.salt)!==u.hash)return {data:{user:null,session:null},error:{message:'Invalid login credentials'}};
      S.cur=u.id;persist(u);return {data:{user:sess().user,session:sess()},error:null}},
    async getSession(){let s=null;try{s=JSON.parse((env.store||localStorage).getItem(SKEY))}catch{}
      const D=env.D();const u=s&&D.users.find(x=>x.id===s.id);if(u&&u.hash.slice(0,24)===s.h&&D.profiles.some(p=>p.id===u.id)){S.cur=u.id;return {data:{session:sess()}}}return {data:{session:null}}},
    async signOut(){S.cur=null;try{(env.store||localStorage).removeItem(SKEY)}catch{}return {error:null}},
    async updateUser(o){const D=env.D();const u=D.users.find(x=>x.id===S.cur);if(!u)return {error:{message:'Belum login'}};
      if(o.email){const un=unOf(o.email);if(reservedName(un)&&!admOf(u.id)||D.users.some(x=>x.id!==u.id&&x.username===un))return {error:{message:'Username sudah digunakan'}};u.username=un}
      if(o.password){u.salt=hexs(crypto.getRandomValues(new Uint8Array(16)));u.hash=await hashPw(o.password,u.salt)}
      env.save(D);const er=env.settle?await env.settle():null;if(er)return {error:{message:er}};persist(u);return {data:{user:{id:u.id}},error:null}}};
  return {auth,seedAdmin,me};
}
