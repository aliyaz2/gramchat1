/* ===================== MODE DEMO LOKAL (tanpa backend) =====================
   Data di localStorage browser ini; sinkron antar-tab lewat BroadcastChannel. Bukan database online. */
async function makeDemoClient(){
  const K='gc_demo_db2',bc=new BroadcastChannel('gc_demo_bus');
  const fresh=()=>{const d={};TABLES.forEach(t=>d[t]=[]);d.groups.push({id:'GRP000001',name:'Global',description:'Grup bawaan seluruh pengguna GramChat',avatar_url:null,owner_id:null,is_global:true,send_perm:'all',edit_perm:'admins',add_perm:'admins',approval:false,created_at:new Date().toISOString()});return d};
  const load=()=>{let d=null;try{d=JSON.parse(localStorage.getItem(K))}catch{}if(!d)d=fresh();TABLES.forEach(t=>d[t]??=[]);return d};
  const save=d=>localStorage.setItem(K,JSON.stringify(d));
  const S={cur:null,uid:()=>S.cur,load,save,settle:null,post:m=>bc.postMessage(m),recv:null,
    userCode(d){let m=80999;d.profiles.forEach(p=>{const n=parseInt(p.user_code,10);if(n>m)m=n});return String(m+1).padStart(6,'0')},
    groupId(d){let m=1;d.groups.forEach(g=>{const n=parseInt(g.id.slice(3),10);if(n>m)m=n});return 'GRP'+String(m+1).padStart(6,'0')}};
  const eng=makeEngine(S);bc.onmessage=m=>{if(S.recv)S.recv(m.data)};
  const acc=makeAccounts({S,eng,D:load,save,settle:null,key:'gc_demo_sess',store:sessionStorage});
  await acc.seedAdmin();
  const FILES=new Map();
  const storage={from:()=>({
    async upload(path,file){if(file.size>1.5*1048576)return {error:{message:'Mode demo: ukuran file maksimal 1,5 MB'}};
      const data=await new Promise((res,rej)=>{const r=new FileReader();r.onload=()=>res(r.result);r.onerror=rej;r.readAsDataURL(file)});FILES.set(path,data);return {data:{path},error:null}},
    getPublicUrl:path=>({data:{publicUrl:FILES.get(path)||''}})})};
  return {auth:acc.auth,from:eng.from,rpc:eng.rpc,channel:eng.channel,removeChannel:eng.removeChannel,storage};
}
