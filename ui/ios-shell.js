// Save Garage for iPhone and iPad: the page runs in the app's WKWebView. Downloads (blob: and same-origin links)
// go to the native share sheet, folder picking uses the iOS document picker, and safe-area class names are set.
// Without the bridge (every computer) this does nothing.
(function () {
  'use strict';
  const bridge = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.SaveGarageIOS;
  if (!bridge || window.__sgIOSShell) return;
  window.__sgIOSShell = true;
  document.documentElement.classList.add('sg-ios');

  const blobs = new Map();
  const make = URL.createObjectURL.bind(URL);
  URL.createObjectURL = function (obj) {
    const url = make(obj);
    if (obj instanceof Blob) blobs.set(url, obj);
    return url;
  };
  const forget = URL.revokeObjectURL.bind(URL);
  URL.revokeObjectURL = function (url) { blobs.delete(url); forget(url); };

  function post(msg) {
    try { bridge.postMessage(msg); } catch (e) { /* the app is going away */ }
  }

  function sendBlob(blob, name) {
    const reader = new FileReader();
    reader.onload = () => post({
      action: 'saveBase64',
      name: name,
      type: blob.type || 'application/octet-stream',
      data: String(reader.result).split(',')[1] || ''
    });
    reader.onerror = () => post({action: 'saveFailed', name: name});
    reader.readAsDataURL(blob);
  }

  function take(a) {
    const href = a.href || '';
    const name = a.getAttribute('download') || href.split('/').pop().split('?')[0] || 'download';
    if (href.startsWith('blob:') || href.startsWith('data:')) {
      const known = blobs.get(href);
      if (known) sendBlob(known, name);
      else fetch(href).then(r => r.blob()).then(b => sendBlob(b, name), () => post({action: 'saveFailed', name: name}));
      return true;
    }
    if (href.startsWith(location.origin + '/')) {
      post({action: 'download', href: href, name: name});
      return true;
    }
    return false;
  }

  document.addEventListener('click', e => {
    const a = e.target && e.target.closest ? e.target.closest('a[download]') : null;
    if (a && take(a)) { e.preventDefault(); e.stopImmediatePropagation(); }
  }, true);
  const click = HTMLAnchorElement.prototype.click;
  HTMLAnchorElement.prototype.click = function () {
    if (this.hasAttribute('download') && take(this)) return;
    return click.call(this);
  };

  function filesFromNative(items) {
    return (items || []).map(item => {
      const bin = Uint8Array.from(atob(item.data || ''), c => c.charCodeAt(0));
      const file = new File([bin], item.name || 'save', {type: item.type || 'application/octet-stream'});
      if (item.relativePath) {
        Object.defineProperty(file, 'webkitRelativePath', {value: item.relativePath, configurable: true, enumerable: true});
      }
      return file;
    });
  }

  function deliver(input, files) {
    if (!input || input.disabled || !files.length) return;
    const dt = new DataTransfer();
    for (const f of files) dt.items.add(f);
    try { input.files = dt.files; } catch (e) {
      Object.defineProperty(input, 'files', {configurable: true, get: () => files});
    }
    input.dispatchEvent(new Event('input', {bubbles: true}));
    input.dispatchEvent(new Event('change', {bubbles: true}));
  }

  let pendingInput = null;
  window.SaveGarageIOS = {
    deliverFiles: function (items) {
      const input = pendingInput;
      pendingInput = null;
      deliver(input, filesFromNative(items));
    },
    cancelPick: function () { pendingInput = null; },
    openSave: function (item) {
      const files = filesFromNative([item]);
      if (!files.length) return;
      const input = document.querySelector('input[data-local-open]');
      if (input) deliver(input, files);
      else post({action: 'openSaveFallback', name: item.name});
    }
  };

  document.addEventListener('click', e => {
    const input = e.target;
    if (!(input instanceof HTMLInputElement) || input.type !== 'file' || input.disabled) return;
    if (!input.hasAttribute('webkitdirectory')) return;   // WKWebView already opens the Files picker for a single file
    e.preventDefault();
    pendingInput = input;
    post({action: 'pickFolder'});
  }, true);

  document.addEventListener('click', e => {
    const button = e.target && e.target.closest ? e.target.closest('[data-xbox-action="signin"]') : null;
    if (!button) return;
    post({action: 'xboxSignIn'});
  }, true);
})();
