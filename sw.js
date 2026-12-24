// BeyPlay offline support. The game page comes from the network when online,
// so a new version appears on the next visit, and from the cache offline.
// Change CACHE when the list of core files or one of the icons changes.
const CACHE='beyplay-v2'
const CORE=['./','./index.html','./manifest.webmanifest','./icons/icon-192.png','./icons/icon-512.png','./icons/maskable-512.png','./icons/apple-180.png']
self.addEventListener('install',e=>e.waitUntil(caches.open(CACHE).then(c=>c.addAll(CORE)).then(()=>self.skipWaiting())))
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(names=>Promise.all(names.filter(n=>n!==CACHE).map(n=>caches.delete(n)))).then(()=>self.clients.claim())))
self.addEventListener('fetch',e=>{
 const req=e.request,url=new URL(req.url)
 // Supabase and the CDN stay online only: VS Teman needs the network anyway.
 if(req.method!=='GET'||url.origin!==location.origin)return
 if(req.mode==='navigate'){
  // Only the game page is cached as the game page; other URLs pass through.
  const home=new URL('./',self.location).pathname
  if(url.pathname!==home&&url.pathname!==home+'index.html')return
  // Always fetch a fresh copy, skipping the HTTP cache, and keep it even if it
  // arrives too late for this visit. A slow or failing server shows the cached game.
  const fresh=fetch(req.url,{cache:'no-cache'}).then(async res=>{if(!res.ok)throw Error(res.status);const c=await caches.open(CACHE);await c.put('./index.html',res.clone());return res})
  e.waitUntil(fresh.catch(()=>{}))
  e.respondWith(Promise.race([fresh,new Promise((_,no)=>setTimeout(()=>no(Error('slow')),4000))]).catch(()=>caches.match('./index.html').then(hit=>hit||fresh)))
  return
 }
 e.respondWith(caches.match(req).then(hit=>hit||fetch(req).then(res=>{if(res.ok){const copy=res.clone();caches.open(CACHE).then(c=>c.put(req,copy))}return res})))
})
