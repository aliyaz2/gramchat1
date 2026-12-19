# Membangun index.html produksi (Supabase + database lokal IndexedDB) dari UI v1.2.5 (p8).
import re,sys
U=sys.argv[1];OUT=sys.argv[2]
a=open(U,encoding='utf-8').read()
a=re.sub(r'<link rel="canonical"[^>]*>\n','',a)
a=re.sub(r'<meta property="og:url"[^>]*>\n','',a)
a=a.replace('__SITE_URL__/','')
a=a.replace('<link rel="icon" type="image/svg+xml" href="icon.svg">\n','')
a=a.replace('<meta name="theme-color" content="#128c4a">','<meta name="theme-color" content="#0b3bb8">')
a=a.replace("const isStaff=u=>!!u&&typeof ADMS!=='undefined'&&ADMS.some(x=>x.id===u.id&&x.role==='owner');","const isStaff=u=>!!u&&u.app_role==='owner';   /* tampilan saja; hak Owner dijaga server (set_badge) */")
assert "u.app_role==='owner'" in a
a=re.sub(r'<!-- Open Graph[^>]*-->','<!-- Open Graph: untuk pratinjau link, ganti path og-image.jpg dengan URL absolut situsmu -->',a)
a=a.replace("SUPABASE_URL:'https://ajthvhycqpdbajckgsgj.supabase.co'","SUPABASE_URL:'https://nqehkwlsfhhecemyvplp.supabase.co'")
a=a.replace("SUPABASE_ANON_KEY:'sb_publishable_5NXT9FL-idjDlI0PJgnGJw_hNIG-ILs'","SUPABASE_ANON_KEY:'sb_publishable_jesUOLuBJUK0mI-orsSXSw_sjz0oILV'")
assert 'nqehkwlsfhhecemyvplp' in a and 'jesUOLuBJUK0mI' in a
assert 'supabase-js@2' in a and 'createClient' in a
open(OUT,'w',encoding='utf-8').write(a)
