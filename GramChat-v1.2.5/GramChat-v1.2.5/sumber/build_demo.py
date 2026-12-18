# Membangun index.html mandiri (mode demo lokal, tanpa backend) dari UI v1.2.5.
import re,sys
U=sys.argv[1];OUT=sys.argv[2]
a=open(U,encoding='utf-8').read()
eng=open('src/engine.js',encoding='utf-8').read()+'\n'+open('src/demo.js',encoding='utf-8').read()
def rep(x,y):
    global a
    assert x in a,'MISSING: '+x[:90]
    a=a.replace(x,y,1)
a=re.sub(r'<link rel="canonical"[^>]*>\n','',a)
a=re.sub(r'<!-- Open Graph[^>]*-->\n','<!-- Open Graph: untuk pratinjau link, ganti path og-image.jpg dengan URL absolut situsmu -->\n',a)
a=re.sub(r'<meta property="og:url"[^>]*>\n','',a)
a=a.replace('__SITE_URL__/','')
a=a.replace('<link rel="icon" type="image/svg+xml" href="icon.svg">\n','')
a=a.replace('<meta name="theme-color" content="#128c4a">','<meta name="theme-color" content="#0b3bb8">')
a=re.sub(r'<script src="https://cdn.jsdelivr.net/npm/@supabase[^>]*></script>\n','',a)
rep("<script>\n</script>\n<script>\n/* ===================== KONFIGURASI","<script>\n"+eng+"\n</script>\n<script>\n/* ===================== KONFIGURASI")
a=re.sub(r"  SUPABASE_URL:[^\n]*\n  SUPABASE_ANON_KEY:[^\n]*\n","",a,count=1)
rep("let sb,me=null;","let sb,me=null,LIVE=false;")
i=a.index("  if(!CONFIG.SUPABASE_URL||!CONFIG.SUPABASE_ANON_KEY)");j=a.index("  authInit();",i)
a=a[:i]+"  try{sb=await makeDemoClient()}catch(e){console.warn(e);sb=null}\n  if(!sb){$('#setup').hidden=false;$('#setup .box').innerHTML='<div class=\"logo\">GramChat</div><h3>Browser tidak mendukung penyimpanan lokal</h3><p>Buka di Chrome, Edge, Firefox, atau Safari terbaru, dan jangan gunakan mode privat.</p>';return}\n"+a[j:]
rep("Pendaftaran berhasil tetapi sesi belum aktif. Nonaktifkan \"Confirm email\" di Supabase (lihat README).","Pendaftaran berhasil tetapi sesi belum aktif. Coba masuk lagi.")
rep('<div class="sw"><span>Backend</span><span class="muted">Supabase · Realtime · Storage</span></div>','<div class="sw"><span>Backend</span><span class="muted">Demo lokal (browser ini)</span></div>')
rep('<p class="muted">Frontend di Vercel, database dan realtime di Supabase.</p>','<p class="muted">Mode demo lokal: semua data tersimpan di browser ini saja. Tidak online dan tidak lintas perangkat. Untuk banyak pengguna, hubungkan ke backend (lihat README).</p>')
open(OUT,'w',encoding='utf-8').write(a)
