(() => {
  const supported = window.isSecureContext && 'Notification' in window && 'serviceWorker' in navigator && 'PushManager' in window;
  const status = message => { window.radarMessage=message; window.dispatchEvent(new Event('radar-alert')); };
  const hex = a => Array.from(new Uint8Array(a), b=>b.toString(16).padStart(2,'0')).join('');
  const hash = async s => hex(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(s)));
  let queue=Promise.resolve();
  const bounded=promise=>new Promise((resolve,reject)=>{
    const timer=setTimeout(()=>reject(Error('timeout')),25000);
    promise.then(resolve,reject).finally(()=>clearTimeout(timer));
  });
  async function configure(action,keys,permission) {
    if(action==='sync' && localStorage.alerts!=='on')return;
    if(action!=='off' && await permission!=='granted'){
      localStorage.alerts='off';
      return status(Notification.permission==='denied'?'Notifications are blocked. Allow them in site settings to try again.':'Notifications skipped. You can enable them later.');
    }
    const cfg=await (await bounded(fetch('/push-config.json'))).json();
    const registration=await navigator.serviceWorker.register('/alerts-worker.js',{scope:'/'});
    const sw=await bounded(navigator.serviceWorker.ready);
    let sub=await bounded(sw.pushManager.getSubscription());
    const endpoint=id=>'https://firestore.googleapis.com/v1/projects/'+cfg.project+'/databases/(default)/documents/alerts/'+id;
    async function remove(){
      if(!localStorage.alertDevice)return;
      const r=await bounded(fetch(endpoint(localStorage.alertDevice),{method:'DELETE'}));
      if(!r.ok && r.status!==404)throw Error('remove');
      localStorage.removeItem('alertDevice');
      localStorage.removeItem('lastSync');
    }
    if(action==='off'){
      if(sub)await bounded(sub.unsubscribe());
      localStorage.alerts='off';
      await remove();
      return status('Notifications off on this browser.');
    }
    if(!sub){
      if(action==='sync'){localStorage.alerts='off';return status('Please enable notifications again.');}
      const bytes=Uint8Array.from(atob(cfg.publicKey.replace(/-/g,'+').replace(/_/g,'/')+'='),c=>c.charCodeAt(0));
      sub=await bounded(sw.pushManager.subscribe({userVisibleOnly:true,applicationServerKey:bytes}));
    }
    const data=sub.toJSON();
    const fp=await hash(data.endpoint);
    if(localStorage.alertFingerprint!==fp)await remove();
    localStorage.alertFingerprint=fp;
    if(!localStorage.alertDevice)localStorage.alertDevice=hex(crypto.getRandomValues(new Uint8Array(32)));
    const topics=(await Promise.all(keys.slice(-250).map(hash))).sort().join(',');
    if(action==='sync' && localStorage.lastSync===topics)return;
    const fields={};
    for(const [k,v] of Object.entries({endpoint:data.endpoint,auth:data.keys.auth,p256dh:data.keys.p256dh,topics}))fields[k]={stringValue:v};
    const res=await bounded(fetch(endpoint(localStorage.alertDevice),{method:'PATCH',headers:{'Content-Type':'application/json'},body:JSON.stringify({fields})}));
    if(!res.ok)throw Error('sync');
    localStorage.lastSync=topics;
    localStorage.alerts='on';
    if(action==='on'){
      status('Alerts enabled. Bookmark exams to follow them.');
      await sw.showNotification('ExamRadar alerts enabled',{body:'You’ll receive updates for saved exams.',tag:'welcome',icon:'/app-icon.png'});
    }
  }
  window.radarAlerts=(action,raw)=>{
    if(!supported)return status('Push unavailable here. Try a supported browser or install the app on your home screen. Calendar reminders still work.');
    const permission=action==='on'?Notification.requestPermission():Notification.permission;
    queue=queue.then(()=>configure(action,JSON.parse(raw),permission)).catch(()=>{
      status(action==='off'?'Could not finish removing this subscription. Check your connection.':'Could not connect to push notifications. Check your connection and browser permissions.');
    });
  };
  if('serviceWorker' in navigator)navigator.serviceWorker.register('/alerts-worker.js',{scope:'/'}).catch(()=>{});
})();