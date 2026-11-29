import { Capacitor } from '@capacitor/core';
import { PushNotifications } from '@capacitor/push-notifications';

if (Capacitor.isNativePlatform()) {
  const emit = (name, detail) => window.dispatchEvent(new CustomEvent(name, { detail }));
  let installed = false;
  let pending = null;
  window.SwiftPush = {
    async enable() {
      if (!window.SWIFTSHOP_PUSH_ENABLED) throw Error('Delivery push setup is not complete yet.');
      if (!installed) {
        await PushNotifications.addListener('registration', ({ value }) => {
          const token={ token:value, platform:Capacitor.getPlatform(), liveNotifications:Capacitor.getPlatform() === 'android' };
          pending?.resolve(token); emit('swift-push-token',token);
        });
        await PushNotifications.addListener('registrationError', error => {
          const message=error.error || 'Could not register notifications.';
          pending?.reject(Error(message)); emit('swift-push-error',{message});
        });
        await PushNotifications.addListener('pushNotificationReceived', notification => emit('swift-delivery-push', notification));
        await PushNotifications.addListener('pushNotificationActionPerformed', ({ notification }) => emit('swift-delivery-push-open', notification));
        installed = true;
      }
      let permission = await PushNotifications.checkPermissions();
      if (permission.receive === 'prompt' || permission.receive === 'prompt-with-rationale') permission = await PushNotifications.requestPermissions();
      if (permission.receive !== 'granted') throw Error('Notifications are disabled. Allow them in your phone settings.');
      // Omit sound: Capacitor treats a supplied name as a res/raw file, not a system tone.
      if (Capacitor.getPlatform() === 'android') await PushNotifications.createChannel({ id: 'delivery-updates-v2', name: 'Order and ride updates', description: 'Order acceptance, preparation, delivery and ride updates', importance: 4, visibility: 0 });
      if(Capacitor.getPlatform()==='android')await PushNotifications.createChannel({id:'swiftshop-promotions-v2',name:'SwiftShop offers',description:'Optional promotions and announcements',importance:3,visibility:0});
      if(pending) return pending.promise;
      let resolve,reject;
      const promise=new Promise((yes,no)=>{resolve=yes;reject=no;});
      const timeout=setTimeout(()=>reject(Error('Notification registration timed out. Check your connection and try again.')),20000);
      pending={promise,resolve,reject};
      try {
        await PushNotifications.register().catch(reject);
        return await promise;
      } finally {clearTimeout(timeout);pending=null;}
    },
    async disable() { if (!window.SWIFTSHOP_PUSH_ENABLED) return; await PushNotifications.unregister(); await PushNotifications.removeAllDeliveredNotifications(); }
  };
}
