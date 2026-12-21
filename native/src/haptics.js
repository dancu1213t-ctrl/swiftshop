import { Capacitor } from '@capacitor/core';
import { Haptics, ImpactStyle } from '@capacitor/haptics';

// Feedback must never interrupt a cart action on unsupported or inactive devices.
if (Capacitor.isNativePlatform()) {
  let last = -Infinity;
  window.SwiftHaptics = {
    tap() {
      const now = performance.now();
      if (document.hidden || now - last < 80) return;
      last = now;
      try { Promise.resolve(Haptics.impact({ style: ImpactStyle.Light })).catch(() => {}); } catch {}
    }
  };
}
