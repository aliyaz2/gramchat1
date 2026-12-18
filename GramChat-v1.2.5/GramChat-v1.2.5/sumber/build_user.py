# Membangun artefak dari index.html milik pengguna (v1.2.0), tanpa Supabase, memakai database bersama artefak.
import re,sys
U=sys.argv[1];OUT=sys.argv[2]
a=open(U).read()
eng=open('src/engine.js').read()+'\n'+open('src/live.js').read()
def rep(x,y,cnt=1):
    global a
    assert x in a,'MISSING: '+x[:90]
    a=a.replace(x,y,cnt)
# kepala: buang tag yang hanya berguna untuk hosting sendiri / Supabase
a=re.sub(r'<link rel="(canonical|manifest|apple-touch-icon)"[^>]*>\n','',a)
a=re.sub(r'<link rel="icon"(?![^>]*href="data:)[^>]*>\n','',a)
a=re.sub(r'<!--.*?-->\n','',a,flags=re.S)
a=re.sub(r'<meta (property="og:[^>]*|name="twitter:[^>]*|name="theme-color"[^>]*|name="description"[^>]*)>\n','',a)
a=re.sub(r'<script src="https://cdn.jsdelivr.net/npm/@supabase[^>]*></script>\n','',a)
# mesin database bersama
rep("<script>\n</script>\n<script>\n/* ===================== KONFIGURASI","<script>\n"+eng+"\n</script>\n<script>\n/* ===================== KONFIGURASI")
a=re.sub(r"  SUPABASE_URL:[^\n]*\n  SUPABASE_ANON_KEY:[^\n]*\n","",a,count=1)
rep("let sb,me=null;","let sb,me=null,LIVE=false;")
i=a.index("  if(!CONFIG.SUPABASE_URL||!CONFIG.SUPABASE_ANON_KEY)");j=a.index("  authInit();",i)
a=a[:i]+"""  LIVE=true;try{sb=await makeLiveClient(window.claude)}catch(e){console.warn(e);sb=null}
  if(!sb){$('#setup').hidden=false;$('#setup .box').innerHTML='<div class="logo">GramChat</div><h3>Halaman ini butuh akun claude.ai</h3><p>Buka lewat link yang dibagikan sambil masuk ke claude.ai. Pemilik halaman perlu memberi akses <b>Contributor</b> agar kamu bisa menulis pesan.</p>';return}
"""+a[j:]
rep("Pendaftaran berhasil tetapi sesi belum aktif. Nonaktifkan \"Confirm email\" di Supabase (lihat README).","Pendaftaran berhasil tetapi sesi belum aktif. Coba masuk lagi.")
# pengaturan
rep('<div class="sw"><span>Backend</span><span class="muted">Supabase · Realtime · Storage</span></div>','<div class="sw"><span>Backend</span><span class="muted">Database bersama (artefak) · Realtime</span></div>')
rep('<p class="muted">Frontend di Vercel, database dan realtime di Supabase.</p>','<p class="muted">Semua akun memakai database bersama halaman ini. Panggilan suara/video dan rekam suara tidak tersedia di sini.</p>')
# versi
# panggilan & suara di artefak
rep("  closeModal();if(CALL)return toast('Sedang dalam panggilan');","  closeModal();if(LIVE)return toast('Panggilan suara/video tidak bisa dijalankan di halaman ini: mikrofon, kamera, dan WebRTC diblokir.');if(CALL)return toast('Sedang dalam panggilan');")
rep("const maxRec=()=>300;","const maxRec=()=>60;")
rep("audioBitsPerSecond:32000}:{audioBitsPerSecond:32000}","audioBitsPerSecond:16000}:{audioBitsPerSecond:16000}")
rep("toast('Mikrofon tidak bisa diakses. Izinkan akses mikrofon di browser.')","toast('Mikrofon diblokir di halaman artefak, jadi rekam suara belum bisa dipakai di sini.')")
# bungkus artefak
a=a.replace('<!doctype html>\n','').replace('<html lang="id">\n','').replace('<head>\n','').replace('<meta charset="utf-8">\n','')
a=re.sub(r'<meta name="viewport"[^>]*>\n','',a).replace('</head>\n<body>\n','').replace('</body>\n</html>\n','').replace('</body>\n</html>','')
open(OUT,'w').write(a)
