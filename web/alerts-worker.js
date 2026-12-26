self.addEventListener('install',event=>event.waitUntil(self.skipWaiting()));
self.addEventListener('activate',event=>event.waitUntil(self.clients.claim()));
self.addEventListener('push',event=>{
  const d=event.data?.json()||{};
  const body=d.updates>1?d.updates+' saved exams have new information.':(d.stage||'Notice')+' • Open Saved to see the latest details.';
  event.waitUntil(self.registration.showNotification('ExamRadar · Saved exams',{body,icon:'/app-icon.png',tag:'saved-updates'}));
});
self.addEventListener('notificationclick',event=>{
  event.notification.close();
  event.waitUntil(self.clients.openWindow('/#saved'));
});