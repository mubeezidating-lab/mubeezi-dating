const CACHE_NAME="mubeezi-admin-shell-v1";
const SHELL=["./","./index.html","./manifest.webmanifest","./icon.svg"];
self.addEventListener("install",event=>{
 event.waitUntil(caches.open(CACHE_NAME).then(cache=>cache.addAll(SHELL)));
 self.skipWaiting();
});
self.addEventListener("activate",event=>{
 event.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(key=>key!==CACHE_NAME).map(key=>caches.delete(key)))));
 self.clients.claim();
});
self.addEventListener("fetch",event=>{
 const url=new URL(event.request.url);
 if(event.request.method!=="GET" || url.origin!==self.location.origin) return;
 // Never cache protected admin pages or Supabase data.
 if(url.pathname.endsWith("/admin.html") || url.pathname.endsWith("/admin-stats.html")) return;
 if(url.pathname.includes("/rest/") || url.pathname.includes("/auth/") || url.pathname.includes("/storage/")) return;
 if(url.pathname.includes("/admin-app/")){
  event.respondWith(fetch(event.request).then(response=>{
   if(response.ok){const copy=response.clone();caches.open(CACHE_NAME).then(cache=>cache.put(event.request,copy));}
   return response;
  }).catch(()=>caches.match(event.request)));
 }
});