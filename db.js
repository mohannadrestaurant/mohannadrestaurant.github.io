// Data layer: Supabase (live, shared) when window.SUPABASE is set, otherwise a local same-device demo store.
(function(){
const cfg=window.SUPABASE;
const DB={mode:cfg?'live':'local'};
const K='mm_';
const get=(k,d)=>{try{const v=JSON.parse(localStorage.getItem(K+k));return v==null?d:v}catch(e){return d}};
const bc=('BroadcastChannel' in window)?new BroadcastChannel('mm'):null;
const ls=[];
const fire=()=>ls.forEach(f=>f());
if(bc)bc.onmessage=fire;
addEventListener('storage',e=>{if(e.key&&e.key.indexOf(K)==0)fire()});
const put=(k,v)=>{localStorage.setItem(K+k,JSON.stringify(v));if(bc)bc.postMessage(k);fire()};
if(!cfg){
 DB.signIn=async()=>{};DB.signOut=async()=>{};DB.updatePassword=async()=>{};DB.history=async()=>[];DB.expList=async()=>JSON.parse(localStorage.mm_exp||'[]');DB.expSave=async r=>{const l=JSON.parse(localStorage.mm_exp||'[]');if(r.id){Object.assign(l.find(x=>x.id==r.id),r)}else{r.id='e'+Date.now();l.push(r)}localStorage.mm_exp=JSON.stringify(l)};DB.expDelete=async id=>{localStorage.mm_exp=JSON.stringify(JSON.parse(localStorage.mm_exp||'[]').filter(x=>x.id!=id))};DB.staffList=async()=>JSON.parse(localStorage.mm_staff||'[]');DB.staffSave=async r=>{const l=JSON.parse(localStorage.mm_staff||'[]');if(r.id){Object.assign(l.find(x=>x.id==r.id),r)}else{r.id='s'+Date.now();l.push(r)}localStorage.mm_staff=JSON.stringify(l)};DB.staffDelete=async id=>{localStorage.mm_staff=JSON.stringify(JSON.parse(localStorage.mm_staff||'[]').filter(x=>x.id!=id))};DB.role=async()=>'owner';
 DB.watchOrders=cb=>{const f=()=>cb(get('orders',[]));ls.push(f);f()};
 DB.watchOrder=(id,cb)=>{const f=()=>cb(get('orders',[]).find(o=>o.id==id)||null);ls.push(f);f()};
 DB.addOrder=async o=>{const l=get('orders',[]);o.id='L'+Date.now();l.push(o);put('orders',l);return o.id};
 DB.setStatus=async(id,s)=>{const l=get('orders',[]);const o=l.find(x=>x.id==id);if(o){o.status=s;put('orders',l)}};
 DB.uploadImage=async(blob)=>new Promise(r=>{const f=new FileReader();f.onload=()=>r(f.result);f.readAsDataURL(blob)});
 DB.watchMenu=()=>{};DB.getSettings=async()=>null;DB.saveSettings=async s=>{};DB.accounts=async()=>[];DB.createAccount=async()=>{};DB.deleteAccount=async()=>{};DB.setAccountPw=async()=>{};
 DB.saveMenu=async()=>{};
}else{
 let client;const P=()=>client||(client=import('https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/+esm').then(m=>m.createClient(cfg.url,cfg.key,{auth:{persistSession:true,autoRefreshToken:true,storageKey:'mm-auth'}})).catch(e=>{client=null;throw e}));
 const map=r=>({id:r.id,table:r.table_no,items:r.items,total:Number(r.total),notes:r.notes,status:r.status,createdAt:Number(r.created_at)});
 const sub=(tbl,load,poll)=>{let subscribed=false;const run=()=>{if(!navigator.onLine)return;Promise.resolve().then(load).catch(()=>{});if(!subscribed){subscribed=true;P().then(c=>c.channel('c'+Math.random()).on('postgres_changes',{event:'*',schema:'public',table:tbl},run).subscribe()).catch(()=>{subscribed=false})}};run();addEventListener('online',run);setInterval(run,poll||20000)};
 DB.signIn=async(email,pw)=>{const c=await P();const {error}=await c.auth.signInWithPassword({email,password:pw});if(error)throw error};
 DB.signOut=async()=>{const c=await P();await c.auth.signOut()};
 DB.updatePassword=async pw=>{const c=await P();const {error}=await c.auth.updateUser({password:pw});if(error)throw error};
 DB.history=async()=>{const c=await P();const {data}=await c.from('daily_history').select('*').order('day',{ascending:false}).limit(90);return data||[]};
 DB.staffList=async()=>{const c=await P();const {data,error}=await c.from('staff').select('*').order('created_at');if(error)throw error;return data||[]};
 DB.staffSave=async r=>{const c=await P();const {error}=r.id?await c.from('staff').update(r).eq('id',r.id):await c.from('staff').insert(r);if(error)throw error};
 DB.staffDelete=async id=>{const c=await P();const {error}=await c.from('staff').delete().eq('id',id);if(error)throw error};
 DB.expList=async()=>{const c=await P();const {data,error}=await c.from('expenses').select('*').order('day',{ascending:false}).order('created_at',{ascending:false}).limit(500);if(error)throw error;return data||[]};
 DB.expSave=async r=>{const c=await P();const {error}=r.id?await c.from('expenses').update(r).eq('id',r.id):await c.from('expenses').insert(r);if(error)throw error};
 DB.expDelete=async id=>{const c=await P();const {error}=await c.from('expenses').delete().eq('id',id);if(error)throw error};
 DB.role=async()=>{const c=await P();const {data:{session}}=await c.auth.getSession();if(!session)return null;const {data}=await c.from('profiles').select('role').eq('user_id',session.user.id).maybeSingle();return data?data.role:null};
 DB.watchOrders=(cb,poll)=>{sub('orders',async()=>{const c=await P();const {data}=await c.from('orders').select('*').order('created_at');if(data)cb(data.map(map))},poll)};
 DB.watchOrder=(id,cb)=>{let last='';const f=async()=>{const c=await P();const {data}=await c.rpc('order_status',{p_id:id});if(!data||data===last)return;last=data;const snap=get('lastOrderData',{});cb({id,status:data,table:snap.table,total:snap.total,items:snap.items||[]})};const track=()=>{if(navigator.onLine)f().catch(()=>{})};track();const iv=setInterval(track,4000);return()=>clearInterval(iv)};
 DB.addOrder=async o=>{const c=await P();const {data,error}=await c.rpc('place_order',{p_table:o.table||'',p_items:o.items.map(i=>({id:i.id,qty:i.qty})),p_notes:o.notes||''});if(error)throw error;localStorage.setItem(K+'lastOrderData',JSON.stringify({table:o.table,total:o.total,items:o.items}));return data};
 DB.setStatus=async(id,s)=>{const c=await P();const {error}=await c.from('orders').update({status:s}).eq('id',id);if(error)throw error};
 DB.watchMenu=cb=>{sub('config',async()=>{const c=await P();const {data}=await c.from('config').select('data').eq('key','menu').maybeSingle();cb(data?data.data:null)})};
 DB.uploadImage=async(blob,key)=>{const c=await P();const path='items/'+key+'-'+Date.now()+'.jpg';const {error}=await c.storage.from('menu-images').upload(path,blob,{contentType:'image/jpeg',upsert:false});if(error)throw error;return cfg.url+'/storage/v1/object/public/menu-images/'+path};
 DB.saveSettings=async s=>{const c=await P();const {error}=await c.from('config').upsert({key:'settings',data:s});if(error)throw error};
 DB.accounts=async()=>{const c=await P();const {data,error}=await c.rpc('list_accounts');if(error)throw error;return data||[]};
 DB.createAccount=async(e,p,r)=>{const c=await P();const {error}=await c.rpc('create_account',{p_email:e,p_password:p,p_role:r});if(error)throw error};
 DB.deleteAccount=async id=>{const c=await P();const {error}=await c.rpc('delete_account',{p_uid:id});if(error)throw error};
 DB.setAccountPw=async(id,p)=>{const c=await P();const {error}=await c.rpc('set_account_password',{p_uid:id,p_password:p});if(error)throw error};
 DB.saveMenu=async m=>{const c=await P();const {error}=await c.from('config').upsert({key:'menu',data:m});if(error)throw error};
}
window.DB=DB;
})();
