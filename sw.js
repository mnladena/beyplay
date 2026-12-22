// BeyPlay offline support. The game page comes from the network when online,
// so a new version appears on the next visit, and from the cache offline.
// Change CACHE when the list of core files changes.
const CACHE='beyplay-v1'
const CORE=['./','./index.html','./manifest.webmanifest','./icons/icon-192.png','./icons/icon-512.png','./icons/maskable-512.png','./icons/apple-180.png']
self.addEventListener('install',e=>e.waitUntil(caches.open(CACHE).then(c=>c.addAll(CORE)).then(()=>self.skipWaiting())))
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(names=>Promise.all(names.filter(n=>n!==CACHE).map(n=>caches.delete(n)))).then(()=>self.clients.claim())))
// A slow connection falls back to the cached page after a few seconds.
const network=(req,ms)=>Promise.race([fetch(req),new Promise((_,no)=>setTimeout(()=>no(Error('slow')),ms))])
self.addEventListener('fetch',e=>{
 const req=e.request,url=new URL(req.url)
 // Supabase and the CDN stay online only: VS Teman needs the network anyway.
 if(req.method!=='GET'||url.origin!==location.origin)return
 if(req.mode==='navigate'){
  e.respondWith(network(req,4000).then(res=>{if(res.ok){const copy=res.clone();caches.open(CACHE).then(c=>c.put('./index.html',copy))}return res})
   .catch(()=>caches.match('./index.html')))
  return
 }
 e.respondWith(caches.match(req).then(hit=>hit||fetch(req).then(res=>{if(res.ok){const copy=res.clone();caches.open(CACHE).then(c=>c.put(req,copy))}return res})))
})
