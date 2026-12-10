importScripts('https://www.gstatic.com/firebasejs/11.6.1/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/11.6.1/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyB72jhjMa7a-27Bs-aSYGdCeRW88nN_OKo',
  authDomain: 'cbn-amathus-atamel.firebaseapp.com',
  projectId: 'cbn-amathus-atamel',
  storageBucket: 'cbn-amathus-atamel.firebasestorage.app',
  messagingSenderId: '652159231495',
  appId: '1:652159231495:web:f8436cf05a1c13f2e1eca2',
});

const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
  // If FCM already included a notification payload, the browser displays it automatically.
  // Only manually show one for data-only payloads.
  if (payload && payload.notification) {
    return;
  }
  const data = (payload && payload.data) || {};
  const title = data.title || 'Cyprus Bicommunal News';
  const body = data.body || 'Your new 5-minute Cyprus news review is ready.';
  const basePath = '/apps/cyprus-bicommunal-news/';
  return self.registration.showNotification(title, {
    body,
    icon: `${basePath}icons/Icon-192.png`,
    badge: `${basePath}icons/Icon-192.png`,
    tag: 'amathus-briefing',
    data: { url: data.url || basePath },
  });
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const targetUrl =
    (event.notification && event.notification.data && event.notification.data.url) ||
    '/apps/cyprus-bicommunal-news/';
  event.waitUntil(
    self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then((clientList) => {
      for (const client of clientList) {
        if ('focus' in client) {
          return client.focus();
        }
      }
      if (self.clients.openWindow) {
        return self.clients.openWindow(targetUrl);
      }
    })
  );
});
