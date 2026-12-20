# p8 -> p9 (build Supabase): centang hitam, ganti sandi wajib untuk Owner, Keluar + Hapus akun di paling bawah Setelan
a=open('v125/p8.html',encoding='utf-8').read()
def rep(x,y):
    global a
    assert x in a,'MISSING: '+x[:90]
    a=a.replace(x,y,1)
# email login sesuai paket Supabase
rep("const EM=u=>u+'@users.gramchat.app';","const EM=u=>u+'@users.gramchat.id';")
# centang hitam
rep("purple:['#8e44ad','Ungu']};","purple:['#8e44ad','Ungu'],black:['#111111','Hitam']};")
rep('<circle cx="12" cy="12" r="11" fill="${x[0]}"/>','<circle cx="12" cy="12" r="11" fill="${x[0]}"/>${c===\'black\'?\'<circle cx="12" cy="12" r="10.4" fill="none" stroke="#fff" stroke-opacity=".6" stroke-width="1.2"/>\':\'\'}')
# GL.clearUser bisa ikut menghapus riwayat panggilan
rep("clearUser:async uid=>{for(const s of ['messages','media'])","clearUser:async(uid,all)=>{for(const s of ['messages','media',...(all?['calls']:[])])")
# Setelan: Logout di atas dihapus, Keluar + Hapus akun di paling bawah
rep('  <div class="sw"><span>Logout</span><button class="btn sm red" id="lo">Keluar</button></div>\n','')
rep('<button class="btn sm red" id="lcX">Hapus</button></div></div>`;',
    '<button class="btn sm red" id="lcX">Hapus</button></div>\n  <div class="sec" style="margin:0 -16px">Keluar &amp; hapus akun</div>\n  <div class="sw"><span>Keluar dari akun ini</span><button class="btn sm red" id="lo">Keluar</button></div>\n  <div class="sw"><span>Hapus akun saya</span><button class="btn sm red" id="delAcc">Hapus akun</button></div>\n  <p class="muted">Menghapus akun bersifat permanen: profil, kontak, pesan di server, dan saluran milikmu ikut terhapus. Grup dan komunitas yang kamu miliki diserahkan ke anggota lain.</p></div>`;')
rep("  $('#lo').onclick=logout;","  $('#lo').onclick=logout;$('#delAcc').onclick=deleteAccount;")
FUNCS=r'''
async function deleteAccount(){
  const u=await askText('Hapus akun secara permanen? Ketik username kamu ('+me.username+') untuk konfirmasi.',{ok:'Hapus akun',ph:me.username});
  if(u===null)return;if(u.trim().toLowerCase()!==me.username)return toast('Username tidak cocok. Akun tidak dihapus.');
  try{const {data}=await sb.storage.from('media').list(me.id,{limit:1000});if(data&&data.length)await sb.storage.from('media').remove(data.map(f=>me.id+'/'+f.name))}catch(e){}
  const {error}=await sb.rpc('delete_my_account');
  if(error)return toast('Gagal menghapus akun: '+error.message);
  try{await GL.clearUser(me.id,true)}catch(e){}
  try{await sb.auth.signOut()}catch(e){}
  location.reload();
}
function forcePw(){      /* Owner dengan sandi awal: layar ini tidak bisa ditutup sebelum sandi diganti */
  if($('#forcePw'))return;const d=document.createElement('div');d.id='forcePw';
  d.style.cssText='position:fixed;inset:0;z-index:300;background:linear-gradient(160deg,#0a58ff,#0840c0 50%,#05080d);display:grid;place-items:center;padding:16px;overflow:auto';
  d.innerHTML=`<div class="box"><div class="logo">GramChat</div><h3>Ganti sandi dulu</h3><p class="muted">Akun ini masih memakai sandi awal. Buat sandi baru sebelum melanjutkan. Fitur Owner terkunci sampai sandi diganti.</p>
  <div class="f"><div class="pw"><input id="fp1" type="password" placeholder="Sandi baru (min. 8 karakter)" autocomplete="new-password"></div></div>
  <div class="f"><div class="pw"><input id="fp2" type="password" placeholder="Ulangi sandi baru" autocomplete="new-password"></div></div>
  <button class="btn" id="fpb" style="width:100%">Simpan sandi</button><div id="fpe" class="err"></div>
  <button class="btn ghost" id="fpo" style="width:100%;margin-top:8px">Keluar</button></div>`;
  document.body.appendChild(d);
  $('#fpo').onclick=logout;
  $('#fpb').onclick=async()=>{const a=$('#fp1').value,e=$('#fpe');
    if(a.length<8)return e.textContent='Minimal 8 karakter';if(a!==$('#fp2').value)return e.textContent='Konfirmasi tidak sama';
    if(a.toLowerCase()==='admin123')return e.textContent='Sandi baru tidak boleh sama dengan sandi awal';
    $('#fpb').disabled=true;const {error}=await sb.auth.updateUser({password:a});
    if(error){$('#fpb').disabled=false;return e.textContent=error.message}
    for(let i=0;i<4;i++){const {data}=await sb.from('profiles').select('*').eq('id',me.id).single();if(data&&!data.must_change_password){me=data;P[me.id]=me;break}await new Promise(r=>setTimeout(r,500))}
    d.remove();toast('Sandi diganti. Fitur Owner aktif.')};
}
'''
rep("async function logout(){",FUNCS+"async function logout(){")
rep("buildNav();await loadAll();renderSide();realtime();","if(me.must_change_password)forcePw();buildNav();await loadAll();renderSide();realtime();")
open('v125/p9.html','w',encoding='utf-8').write(a)
print('p9',len(a))
