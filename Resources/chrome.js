// Injected into app.monarch.com (main frame only) at document end.
// - Moves Monarch's sidebar logo in front of the page title (the traffic lights took its place).
// - Holds the page's resize notifications while the sidebar animates (see resize.js).
// - Asks the native side to drag the window on a mousedown in empty header space.
// One MutationObserver, batched into at most one pass per ~16 ms. (A timer, not
// requestAnimationFrame: rAF stops entirely while the window is hidden or covered.)
(() => {
  if (window.__chromeInit) return;
  window.__chromeInit = true;

  const HEADER = '[class~="group/header"]';
  const INTERACTIVE = 'button, a, input, select, textarea, label, [contenteditable=""], [contenteditable="true"], ' +
    '[role=button], [role=tab], [role=combobox], [role=menuitem], [role=option], [role=switch], [role=checkbox], [role=link]';
  const post = (msg) => { try { window.webkit.messageHandlers.chrome.postMessage(msg); } catch (_) {} };

  const logo = document.createElement('button');
  logo.id = '__homelogo';
  logo.title = 'Dashboard';
  logo.type = 'button';
  logo.addEventListener('click', () => {
    const a = document.querySelector('[data-sidebar] a[href="/dashboard"]');
    if (a) a.click(); else location.assign('/dashboard');
  });

  // Monarch flips data-pinned / data-collapsing the moment the sidebar starts to open or close;
  // its width animation takes 0.3 s.
  let sidebar = null;
  const sidebarWatch = new MutationObserver(() => { if (window.__holdResize) window.__holdResize(400); });

  const ensure = () => {
    const sb = document.querySelector('[data-sidebar]');
    if (sb !== sidebar) {
      sidebarWatch.disconnect();
      sidebar = sb;
      if (sb) sidebarWatch.observe(sb, { attributes: true, attributeFilter: ['data-pinned', 'data-collapsing'] });
    }
    const header = document.querySelector(HEADER);
    if (!header) return;
    if (!logo.firstChild) {
      const src = document.querySelector('svg[aria-label="Monarch home"], button[aria-label="Expand navigation"] svg');
      if (src) {
        const copy = src.cloneNode(true);
        copy.removeAttribute('class');
        copy.removeAttribute('aria-label');
        copy.setAttribute('aria-hidden', 'true');
        logo.appendChild(copy);
      }
    }
    const crumbs = header.querySelector('nav[aria-label="Breadcrumb"]');
    const slot = crumbs && crumbs.closest('div.h-full');
    if (slot && logo.firstChild && logo.nextSibling !== slot) slot.parentElement.insertBefore(logo, slot);
  };

  let queued = false;
  const schedule = () => {
    if (queued) return;
    queued = true;
    setTimeout(() => {
      queued = false;
      if (!window.__chromeDebug) return ensure();
      const t = performance.now(); ensure();
      const st = window.__chromeStats || (window.__chromeStats = { runs: 0, ms: 0 });
      st.runs++; st.ms += performance.now() - t;
    }, 16);
  };
  ensure();
  new MutationObserver(schedule).observe(document.body, { childList: true, subtree: true });

  // Window dragging. Empty header space drags; so does a thin strip along the top edge (pages
  // without a header, like sign-in). Nothing inside the sidebar ever drags, including its
  // hover flyout, which overlaps the header when the sidebar is collapsed.
  const draggable = (e) => {
    const t = e.target;
    if (!(t instanceof Element)) return false;
    if (t.closest('[data-sidebar], ' + INTERACTIVE)) return false;
    if (t.closest(HEADER)) return true;
    return e.clientY < 12;
  };
  window.addEventListener('mousedown', (e) => {
    if (e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
    if (!draggable(e)) return;
    e.preventDefault();  // no text selection while dragging the window
    post({ type: 'drag', clicks: e.detail });
  }, true);
})();
