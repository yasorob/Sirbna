// Shows Sirbna's alerts while it is closed. See supabase/functions/push.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));

self.addEventListener('push', (event) => {
  let note = {};
  try { note = event.data.json(); } catch { /* an empty alert */ }
  event.waitUntil((async () => {
    const open = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    // The app itself tells what happens while it is on the screen. An iPhone
    // stops alerts from pages that stay silent, so there it is always shown.
    const chrome = /Chrome\//.test(self.navigator.userAgent);
    if (chrome && open.some((c) => c.visibilityState === 'visible')) return;
    await self.registration.showNotification(note.title || 'سربنا', {
      body: note.body || '',
      tag: note.tag,
      renotify: Boolean(note.tag),
      requireInteraction: Boolean(note.urgent),
      icon: 'icons/Icon-192.png',
      badge: 'icons/Icon-192.png',
    });
  })());
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil((async () => {
    const home = new URL('./', self.location.href).href;
    for (const c of await self.clients.matchAll({ type: 'window', includeUncontrolled: true })) {
      if (c.url.startsWith(home) && 'focus' in c) return c.focus();
    }
    return self.clients.openWindow(home);
  })());
});
