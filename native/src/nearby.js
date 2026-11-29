import { Capacitor, registerPlugin } from '@capacitor/core';
if (Capacitor.isNativePlatform() && Capacitor.getPlatform() === 'ios') {
  const native = registerPlugin('SwiftNearby');
  window.SwiftNearbyTransport = {
    capabilities: () => native.capabilities(),
    start: options => native.start(options),
    connect: options => native.connect(options),
    accept: options => native.accept(options),
    stop: () => native.stop(),
    async listen(handler) {
      const listener = await native.addListener('nearby', handler);
      return () => listener.remove();
    }
  };
}
