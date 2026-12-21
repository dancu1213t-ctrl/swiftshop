/* Swipe reveals an explicit Remove action; dragging alone never deletes an item. */
(() => {
  'use strict';
  let current = null, gesture = null;
  const busy = () => !!(window.swiftOrderSending || window.SwiftNearby?.busy);
  const close = () => {
    if (current) { current.classList.remove('cs-open'); current.querySelector('.cs-remove').hidden = true; current.setAttribute('aria-expanded', 'false'); }
    current = null;
  };
  function reveal(row) {
    close(); if (busy() || !row.isConnected) return;
    current = row; row.classList.add('cs-open'); row.querySelector('.cs-remove').hidden = false; row.setAttribute('aria-expanded', 'true');
  }
  function boot() {
    const host = document.getElementById('cartPanelItems'); if (!host) return;
    const status = document.createElement('p'); status.className = 'cs-status'; status.setAttribute('role', 'status'); status.setAttribute('aria-live', 'polite'); host.after(status);
    function prepare() {
      for (const row of host.querySelectorAll('.customer-cart-item[data-cart-name]:not(.cs-ready)')) {
        row.classList.add('cs-ready'); row.tabIndex = 0; row.setAttribute('aria-expanded', 'false');
        const name = row.querySelector('.customer-cart-item-copy>strong')?.textContent || 'item';
        const account = localStorage.getItem('userPhone');
        row.setAttribute('aria-label', name + '. Swipe left or press Enter to show Remove.');
        const content = document.createElement('div'); content.className = 'cs-content'; content.append(...row.childNodes);
        const remove = document.createElement('button'); remove.type = 'button'; remove.className = 'cs-remove'; remove.textContent = 'Remove'; remove.hidden = true; remove.setAttribute('aria-label', 'Remove all ' + name);
        remove.onclick = () => {
          if (busy() || account !== localStorage.getItem('userPhone')) { close(); return; }
          const next = row.nextElementSibling || row.previousElementSibling;
          if (window.removeCartItem?.(row.dataset.cartName)) { close(); status.textContent = name + ' removed from your cart.'; (next?.isConnected ? next : host).focus?.(); }
        };
        row.append(content, remove);
        row.addEventListener('keydown', e => { if (e.target !== row) return; if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); reveal(row); remove.focus(); } else if (e.key === 'Escape') close(); });
      }
    }
    host.tabIndex = -1;
    host.addEventListener('touchstart', e => {
      gesture = null;
      if (busy() || e.touches.length !== 1 || e.target.closest('button,a,input,select,textarea')) return;
      const row = e.target.closest('.cs-ready'); if (!row) return;
      close(); const p = e.touches[0]; row.classList.add('cs-dragging'); gesture = { row, x: p.clientX, y: p.clientY, dx: 0, locked: false };
    }, { passive: true });
    host.addEventListener('touchmove', e => {
      if (!gesture) return;
      if (e.touches.length !== 1 || busy()) { cancel(); return; }
      const dx = e.touches[0].clientX - gesture.x, dy = e.touches[0].clientY - gesture.y;
      if (!gesture.locked) { if (Math.abs(dy) > 10 && Math.abs(dy) >= Math.abs(dx)) { cancel(); return; } if (dx < -12 && Math.abs(dx) > Math.abs(dy) * 1.4) gesture.locked = true; }
      if (!gesture.locked) return;
      if (e.cancelable) e.preventDefault(); gesture.dx = Math.max(-82, Math.min(0, dx)); gesture.row.style.setProperty('--cs-drag', gesture.dx + 'px');
    }, { passive: false });
    function cancel() { if (gesture) { gesture.row.style.removeProperty('--cs-drag'); gesture.row.classList.remove('cs-dragging'); } gesture = null; }
    host.addEventListener('touchend', () => { const g = gesture; cancel(); if (g?.locked && g.dx <= -52) reveal(g.row); }, { passive: true });
    host.addEventListener('touchcancel', cancel, { passive: true });
    new MutationObserver(() => { if (current && !current.isConnected) close(); cancel(); prepare(); }).observe(host, { childList: true });
    document.addEventListener('click', e => { if (current && !current.contains(e.target)) close(); });
    for (const name of ['swift-customer-session-ready', 'swift-region-change', 'pagehide']) window.addEventListener(name, () => { cancel(); close(); status.textContent = ''; });
    document.addEventListener('visibilitychange', () => { if (document.hidden) { cancel(); close(); } });
    prepare();
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot, { once: true }); else boot();
})();
