// Staff login gate. Auth.guard(['owner'],start) shows a login form until a user with an allowed role signs in.
window.Auth=(function(){
 const css='#gate{position:fixed;inset:0;z-index:99;background:var(--bgc,#0a0b0f) url(bg.png) center/cover;display:flex;align-items:center;justify-content:center;padding:20px;font-family:"Noto Kufi Arabic","Segoe UI",sans-serif;color:#f4efe8}#gate .b{width:100%;max-width:360px;padding:28px;text-align:center;background:linear-gradient(180deg,#ffffff14,#ffffff08);border:1px solid #ffffff1f;border-radius:22px;backdrop-filter:blur(14px)}#gate h1{font-size:22px;margin:6px 0}#gate .s{color:#9aa6b2;font-size:12px}#gate input{width:100%;margin:8px 0;padding:14px;border-radius:14px;border:1px solid #ffffff2a;background:#ffffff0d;color:#fff;font:inherit;text-align:center;direction:ltr}#gate button{width:100%;margin-top:8px;padding:14px;border:0;border-radius:16px;background:linear-gradient(135deg,var(--gold),var(--gold));color:#2a1a08;font:inherit;font-weight:800;font-size:15px;cursor:pointer}#gate .e{color:#ff9a9a;font-size:13px;min-height:20px;margin-top:8px}';
 function show(title,msg){let g=document.getElementById('gate');if(!g){const s=document.createElement('style');s.textContent=css;document.head.appendChild(s);g=document.createElement('div');g.id='gate';document.body.appendChild(g)}
  g.innerHTML='<div class=b><div style="font-size:38px">🔒</div><h1>'+title+'</h1><div class=s>'+BRAND.restaurant.name_ar+'</div><form id=gf><input id=ge type=email autocomplete=username placeholder="Email" required><input id=gp type=password autocomplete=current-password placeholder="Password" required><button>دخول</button></form><div class=e id=gerr>'+(msg||'')+'</div></div>';return g}
 async function guard(roles,start,title){
  const r=await DB.role();
  if(r&&roles.includes(r)){const g=document.getElementById('gate');if(g)g.remove();window.AUTH_ROLE=r;start();return}
  const g=show(title||'تسجيل الدخول',r?'هاد الحساب ما إله صلاحية لهاي الصفحة':'');
  g.querySelector('#gf').onsubmit=async e=>{e.preventDefault();const b=g.querySelector('button');b.disabled=true;try{await DB.signIn(g.querySelector('#ge').value.trim(),g.querySelector('#gp').value);guard(roles,start,title)}catch(er){g.querySelector('#gerr').textContent='الإيميل أو كلمة السر غلط';b.disabled=false}};
 }
 function changePw(){
  let g=document.getElementById('pwm');if(g)g.remove();
  g=document.createElement('div');g.id='pwm';g.style.cssText='position:fixed;inset:0;z-index:98;background:#000b;display:flex;align-items:center;justify-content:center;padding:20px;font-family:"Noto Kufi Arabic","Segoe UI",sans-serif;color:#f4efe8';
  const i='width:100%;margin:6px 0;padding:13px;border-radius:14px;border:1px solid #ffffff2a;background:#ffffff0d;color:#fff;font:inherit;text-align:center;direction:ltr';
  g.innerHTML='<form id=pwf style="width:100%;max-width:360px;padding:24px;text-align:center;background:#0e1014;border:1px solid #ffffff22;border-radius:22px"><h2 style="font-size:18px;margin-bottom:10px">تغيير كلمة السر</h2><input id=pw1 type=password autocomplete=new-password minlength=8 required placeholder="كلمة السر الجديدة (8 أحرف على الأقل)" style="'+i+'"><input id=pw2 type=password autocomplete=new-password minlength=8 required placeholder="أعد كتابتها" style="'+i+'"><div id=pwe style="min-height:22px;font-size:13px;margin:6px 0;color:#ff9a9a"></div><button style="width:100%;padding:13px;border:0;border-radius:14px;background:var(--gold);color:#2a1a08;font:inherit;font-weight:800;cursor:pointer">حفظ</button><button type=button id=pwc style="width:100%;margin-top:8px;padding:11px;border:1px solid #ffffff26;border-radius:14px;background:none;color:#cfd6dd;font:inherit;cursor:pointer">إلغاء</button></form>';
  document.body.appendChild(g);
  g.querySelector('#pwc').onclick=()=>g.remove();
  g.querySelector('#pwf').onsubmit=async e=>{e.preventDefault();const a=g.querySelector('#pw1').value,b=g.querySelector('#pw2').value,er=g.querySelector('#pwe');
   if(a.length<8){er.textContent='لازم 8 أحرف على الأقل';return}
   if(a!==b){er.textContent='كلمتين السر مش متطابقتين';return}
   try{await DB.updatePassword(a);er.style.color='#3bd1b0';er.textContent='✓ تم تغيير كلمة السر';setTimeout(()=>g.remove(),1500)}catch(x){er.textContent='ما قدرت أغيرها: '+(x.message||'جرب مرة ثانية')}}}
 return{guard,changePw}})();
