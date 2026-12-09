// Injected at document start (main frame). While Monarch's sidebar animates open or closed,
// the page's width changes on every frame, and each change makes every ResizeObserver (charts,
// virtualised lists) re-render. In WebKit that drops frames. This wraps ResizeObserver so that
// while a hold is active, notifications are collected and only the latest size per element is
// delivered once the hold ends. chrome.js starts a hold whenever the sidebar changes state.
(() => {
  const Native = window.ResizeObserver;
  if (!Native || window.__holdResize) return;

  let holdUntil = 0;
  let timer = 0;
  const pending = new Map();  // observer -> { callback, entries: Map(target -> entry) }

  const flush = () => {
    timer = 0;
    const wait = holdUntil - performance.now();
    if (wait > 0) { timer = setTimeout(flush, wait); return; }
    const batch = [...pending];
    pending.clear();
    for (const [observer, { callback, entries }] of batch) {
      try { callback.call(observer, [...entries.values()], observer); }
      catch (e) { setTimeout(() => { throw e; }); }
    }
  };

  // Hold resize notifications for `ms` milliseconds from now.
  Object.defineProperty(window, '__holdResize', {
    value: (ms) => { if (!window.__noResizeHold) holdUntil = Math.max(holdUntil, performance.now() + ms); },
  });

  class HeldResizeObserver extends Native {
    constructor(callback) {
      if (window.__chromeDebug) {
        // Debug builds: count time spent in resize callbacks.
        const inner = callback;
        callback = function (entries, observer) {
          const t = performance.now();
          try { return inner.call(this, entries, observer); }
          finally { const st = window.__roStats || (window.__roStats = { calls: 0, ms: 0 }); st.calls++; st.ms += performance.now() - t; }
        };
      }
      super((entries, observer) => {
        if (performance.now() >= holdUntil && !pending.has(observer)) {
          return callback.call(observer, entries, observer);
        }
        let held = pending.get(observer);
        if (!held) pending.set(observer, held = { callback, entries: new Map() });
        for (const entry of entries) held.entries.set(entry.target, entry);
        if (!timer) timer = setTimeout(flush, Math.max(0, holdUntil - performance.now()));
      });
    }
  }
  window.ResizeObserver = HeldResizeObserver;
})();
