// The page's side of alerts while closed, for the app to call.
window.sirbnaPush = {
  // An iPhone only has this once Sirbna is on the Home Screen.
  supported: () => 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window,
  allowed: () => Notification.permission,
  worker: () => navigator.serviceWorker.register('push-worker.js', { scope: './push/' }),
  current: async () => {
    const worker = await navigator.serviceWorker.getRegistration('./push/');
    const sub = await worker?.pushManager.getSubscription();
    return sub ? JSON.stringify(sub) : '';
  },
  // Asks at once: an iPhone wants the question to come straight from a tap.
  subscribe: async (key) => {
    const answer = await Notification.requestPermission();
    if (answer !== 'granted') return '';
    const worker = await window.sirbnaPush.worker();
    for (let i = 0; i < 50 && !worker.active; i++) await new Promise((r) => setTimeout(r, 100));
    const old = await worker.pushManager.getSubscription();
    if (old) await old.unsubscribe();
    const sub = await worker.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: key });
    return JSON.stringify(sub);
  },
  stop: async () => {
    const worker = await navigator.serviceWorker.getRegistration('./push/');
    const sub = await worker?.pushManager.getSubscription();
    if (sub) await sub.unsubscribe();
  },
};
