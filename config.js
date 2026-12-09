// ==========================================================
// ONE FILE TO RE-BRAND FOR A NEW RESTAURANT
// Change the values below, nothing else. (Menu items: dashboard.)
// ==========================================================
window.BRAND={
 restaurant:{name_ar:"مطعم مهند",name_en:"Mohannad's Restaurant",tagline_ar:"أهلاً وسهلاً",tagline_en:"Welcome",currency:"₪",phone:"+970-000-0000"},
 logoText:"م",            // letter shown in the logo circle
 logoImage:"",            // or a logo file path/URL, e.g. "logo.png" (overrides logoText)
 colors:{gold:"#e9c27a",teal:"#3bd1b0",bg:"#0a0b0f"},   // accent, active/ok, page background
 background:"bg.png",     // background image ("" for plain color)
 tables:10                // number of tables (QR codes)
};
// Supabase public (anon) config. Safe in the browser; access is limited by row level security and staff login.
window.SUPABASE = {url:"https://pmmnvahfyiskgtdqmfbw.supabase.co", key:"eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBtbW52YWhmeWlza2d0ZHFtZmJ3Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY4MjQ0MDAsImV4cCI6MjExMjQwMDQwMH0.wS1SFqBjfkxCiNVXA-3MvZviBvOqEaOH-Ftvva3YX7c"};
(function(){try{const s=JSON.parse(localStorage.getItem('mm_settings')||'null'),B=window.BRAND;if(s){Object.assign(B.restaurant,s.restaurant||{});if(s.logoText)B.logoText=s.logoText;if('logoImage' in s)B.logoImage=s.logoImage||'';if(s.colors)Object.assign(B.colors,s.colors);if(s.tables)B.tables=s.tables;if(s.hours)B.hours=s.hours}
 B.hoursText=B.hours&&B.hours.from&&B.hours.to?B.hours.from+' - '+B.hours.to:'';
 const S=window.SUPABASE;if(S&&!window.__noSettingsSync)fetch(S.url+'/rest/v1/config?key=eq.settings&select=data',{headers:{apikey:S.key}}).then(r=>r.json()).then(a=>{const d=a&&a[0]&&a[0].data;if(!d)return;const nx=JSON.stringify(d);if(nx!==localStorage.getItem('mm_settings')){localStorage.setItem('mm_settings',nx);location.reload()}}).catch(()=>{})}catch(e){}})();
(function(){const B=window.BRAND,c=B.colors,s=document.createElement('style');
 s.textContent=':root{--gold:'+c.gold+';--teal:'+c.teal+';--bgc:'+c.bg+'}body{background-color:'+c.bg+'!important;'+(B.background?'':'background-image:none!important;')+'}';
 document.head.appendChild(s);
 const m=document.querySelector('meta[name=theme-color]');if(m)m.content=c.bg;
 window.brandTitle=function(x){document.title=x+' · '+B.restaurant.name_ar}})();
