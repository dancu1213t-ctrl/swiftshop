import { Capacitor } from '@capacitor/core';
import { App } from '@capacitor/app';
import { Browser } from '@capacitor/browser';
import { Geolocation } from '@capacitor/geolocation';
import { Share } from '@capacitor/share';
import './push.js';
import './nearby.js';
import './haptics.js';

if (Capacitor.isNativePlatform()) {
  document.documentElement.classList.add('native-app');
  App.addListener('appStateChange', ({ isActive }) => {
    window.dispatchEvent(new CustomEvent('swift-app-state', { detail: { isActive } }));
  });
  const webOpen = window.open.bind(window);
  window.open = function (value, target, features) {
    let url;
    try { url = new URL(value, location.href); } catch { return null; }
    if (url.origin === location.origin) return webOpen(value, target, features);
    if (!['https:', 'http:', 'tel:', 'mailto:'].includes(url.protocol)) return null;
    if (['tel:', 'mailto:'].includes(url.protocol)) location.href = url.href;
    else Browser.open({ url: url.href }).catch(() => alert('Could not open the link. Please try again.'));
    return null;
  };
  document.addEventListener('click', event => {
    const anchor = event.target.closest?.('a[href]');
    if (!anchor || event.defaultPrevented) return;
    const url = new URL(anchor.href, location.href);
    if (url.origin !== location.origin && ['http:', 'https:', 'tel:', 'mailto:'].includes(url.protocol)) {
      event.preventDefault(); window.open(url.href, '_blank');
    }
  });
  const geo = {
    getCurrentPosition(success, failure, options = {}) {
      Geolocation.getCurrentPosition({ enableHighAccuracy: !!options.enableHighAccuracy, timeout: options.timeout ?? 15000, maximumAge: options.maximumAge ?? 0 })
        .then(success).catch(error => failure?.({ code: error.code === 'OS-PLUG-GLOC-0003' ? 1 : 2, message: error.message }));
    },
    watchPosition(success, failure, options = {}) {
      const token = ++geo.sequence;
      const pending = Geolocation.watchPosition(options, (position, error) => {
        if (!geo.watches.has(token)) return;
        if (position) success(position); else failure?.(error);
      });
      // Plugin setup can reject before its callback is registered (for example,
      // when location permission is denied). Always consume that rejection.
      pending.catch(error => {
        if (!geo.watches.has(token)) return;
        geo.watches.delete(token);
        failure?.({ code: error.code === 'OS-PLUG-GLOC-0003' ? 1 : 2, message: error.message });
      });
      geo.watches.set(token, pending); return token;
    },
    clearWatch(token) { const pending = geo.watches.get(token); if (pending) pending.then(id => Geolocation.clearWatch({ id })).catch(() => {}); geo.watches.delete(token); },
    sequence: 0, watches: new Map()
  };
  Object.defineProperty(navigator, 'geolocation', { configurable: true, value: geo });
  Object.defineProperty(navigator, 'share', { configurable: true, value: async data => {
    if (data.url && new URL(data.url).origin === location.origin) {
      const base = window.SWIFTSHOP_PUBLIC_URL;
      if (!base) { throw new Error('A public customer website is required to share this link.'); }
      const url = new URL(base); const source=new URL(data.url); url.search=source.search; url.hash=source.hash; data = { ...data, url: url.href };
    }
    try { await Share.share({ title: data.title, text: data.text, url: data.url, dialogTitle: 'Share SwiftShop' }); }
    catch (error) { if (/cancel|dismiss/i.test(error.message || '')) throw new DOMException('Share cancelled', 'AbortError'); throw error; }
  }});
  App.addListener('backButton', ({ canGoBack }) => {
    const entry=window.SwiftAppEntry?.phase;
    if(entry&&entry!=='open'){App.minimizeApp();return;}
    if (window.SwiftNavigation?.back()) return;
    if (canGoBack) history.back();
    else App.minimizeApp();
  });
}
