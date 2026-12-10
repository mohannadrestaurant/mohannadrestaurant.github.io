// Offline cache for the public menu only. Staff pages and API calls are network-only.
const CACHE='mm-public-menu-20261210d';
const ROOT=new URL('./',self.registration.scope);
const INDEX=new URL('index.html',ROOT).href;
const FILES=['index.html','menu.json','bg.png','config.js?v=20261210d','db.js?v=20261210d','manifest.webmanifest','icon-192.png','icon-512.png'];
const PHOTOS=["img/d1.jpg", "img/d2.jpg", "img/d3.jpg", "img/k1.jpg", "img/k2.jpg", "img/k3.jpg", "img/m1.jpg", "img/m2.jpg", "img/m3.jpg", "img/m4.jpg", "img/o1.jpg", "img/o2.jpg", "img/o3.jpg", "img/o4.jpg", "img/o5.jpg", "img/o6.jpg", "img/s1.jpg", "img/s2.jpg", "img/s3.jpg", "img/w1.jpg", "img/w2.jpg", "img/w3.jpg", "img/w4.jpg"];
self.addEventListener('install',event=>event.waitUntil((async()=>{
 const cache=await caches.open(CACHE);
 await cache.addAll([...FILES,...PHOTOS].map(f=>new Request(new URL(f,ROOT),{cache:'reload'})));
 await self.skipWaiting();
})()));
self.addEventListener('activate',event=>event.waitUntil((async()=>{
 const keys=await caches.keys();
 await Promise.all(keys.filter(k=>k.startsWith('mm-public-menu-')&&k!==CACHE).map(k=>caches.delete(k)));
 await self.clients.claim();
})()));
self.addEventListener('fetch',event=>{
 const req=event.request,url=new URL(req.url);
 if(req.method!=='GET'||url.origin!==ROOT.origin||!url.pathname.startsWith(ROOT.pathname))return;
 const path=url.pathname.slice(ROOT.pathname.length);
 let key;
 if(req.mode==='navigate'&&(path===''||path==='index.html'))key=INDEX;
 else if(path==='menu.json')key=new URL(path,ROOT).href;
 else if([...FILES,...PHOTOS].includes(path+url.search))key=url.href;
 else return;
 event.respondWith((async()=>{
  try{const res=await fetch(req);if(res.status<500)return res}catch{}
  return (await (await caches.open(CACHE)).match(key))||Response.error();
 })());
});
