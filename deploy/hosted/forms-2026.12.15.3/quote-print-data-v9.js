(() => {
  'use strict';
  function sessionToken() {
    const tab = sessionStorage.getItem('gude_session_token');
    if (tab) return tab;
    if (JSON.parse(localStorage.getItem('flutter.remember_login')) !== true) return null;
    return JSON.parse(localStorage.getItem('flutter.auth_token'));
  }

  async function read(path, token, signal) {
    const response = await fetch('/api/v1/' + path, {
      signal,
      headers: { Authorization: 'Bearer ' + token },
      cache: 'no-store',
      redirect: 'error',
    });
    if (!response.ok) {
      throw new Error(response.status === 401 ? 'Yeniden oturum açmanız gerekiyor.' :
        'Teklif çıktısı için gerekli bilgiler alınamadı (' + response.status + ').');
    }
    return response.json();
  }

  // Only bundled catalogue assets pass the same path validator as Flutter.
  // Never attach the API token to image requests or follow a redirect.
  async function thumbnail(asset, signal) {
    const url = '/assets/' + asset.split('/').map(encodeURIComponent).join('/');
    const response = await fetch(url, {redirect: 'error', signal});
    if (!response.ok) return null;
    const file = await response.blob();
    if (!file.size || file.size > 5 * 1024 * 1024) return null;
    const image = await createImageBitmap(file);
    try {
      const scale = Math.min(1, 160 / Math.max(image.width, image.height));
      const canvas = document.createElement('canvas');
      canvas.width = Math.max(1, Math.round(image.width * scale));
      canvas.height = Math.max(1, Math.round(image.height * scale));
      const ctx = canvas.getContext('2d');
      ctx.fillStyle = '#fff';
      ctx.fillRect(0, 0, canvas.width, canvas.height);
      ctx.imageSmoothingQuality = 'high';
      ctx.drawImage(image, 0, 0, canvas.width, canvas.height);
      return canvas.toDataURL('image/jpeg', .9);
    } finally {
      image.close();
    }
  }

  async function productPhotos(items, token) {
    const codes = items.map(item => item.product_code || null);
    if (!codes.some(Boolean)) return {};
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 12000);
    const result = {};
    try {
      const catalogue = await read('products/?include_inactive=true', token, controller.signal);
      if (sessionToken() !== token) return {};
      // Only the identifiers needed by Product.presentationCode and image
      // references go to the matcher. Prices and costs stay out of the PDF.
      const products = catalogue.map((p, i) => ({
        id: Number.isSafeInteger(p.id) ? p.id : -i - 1, created_at: '2000-01-01',
        sku: p.sku, model_code: p.model_code, name: p.name, display_name: p.display_name,
        image_url: p.image_url, source_image_path: p.source_image_path, image_path: p.image_path,
      }));
      const assets = JSON.parse(window.teklifProductAssets(JSON.stringify({codes, products})));
      const cache = new Map();
      const queue = Object.entries(assets);
      let next = 0;
      async function worker() {
        while (next < queue.length && !controller.signal.aborted) {
          const [row, paths] = queue[next++];
          for (const path of paths) {
            if (!cache.has(path)) {
              cache.set(path, thumbnail(path, controller.signal).catch(() => null));
            }
            const bytes = await cache.get(path);
            if (bytes) { result[row] = bytes; break; }
          }
        }
      }
      await Promise.all(Array.from({length: Math.min(queue.length, 5)}, worker));
    } catch (_) {
      // Permission, missing assets or a slow catalogue must not block output.
    } finally {
      clearTimeout(timer);
    }
    return result;
  }

  // Native modal stays above the PDF iframe and exposes keyboard controls.
  window.teklifChooseProductImages = (data, selected) => new Promise(resolve => {
    function add(parent, tag, text, css) {
      const el = document.createElement(tag);
      if (text) el.textContent = text;
      if (css) el.style.cssText = css;
      parent.appendChild(el);
      return el;
    }
    const dialog = add(document.body, 'dialog', '',
      'padding:0;border:0;border-radius:18px;box-shadow:0 12px 80px #10243a45;width:min(500px,94vw);color:#19324d;background:white;font:15px/1.4 system-ui,sans-serif');
    dialog.setAttribute('aria-label', 'Ürün görselleri');
    const body = add(dialog, 'div', '', 'display:flex;flex-direction:column;max-height:82dvh');
    add(body, 'h2', 'Ürün görselleri', 'margin:16px 20px 4px;font-size:19px');
    add(body, 'p', 'Bu çıktıda yer alacak görselleri seçin.', 'margin:0 20px 8px;color:#42586d');
    const line = 'display:flex;align-items:center;gap:12px;padding:9px 18px;cursor:pointer;border-bottom:1px solid #e1e8ee';
    function checkbox(parent, checked) {
      const box = add(parent, 'input', '', 'flex:none;width:18px;height:18px;accent-color:#1265a8');
      box.type = 'checkbox';
      box.checked = checked;
      return box;
    }
    const allRow = add(body, 'label', '', line + ';background:#f0f5fa;font-weight:600');
    const all = checkbox(allRow, false);
    const count = add(allRow, 'span');
    const list = add(body, 'div', '', 'overflow:auto;min-height:0;overscroll-behavior:contain');
    const boxes = Object.entries(data.productImages).map(([index, photo]) => {
      const item = data.quote.items[Number(index)];
      const label = add(list, 'label', '', line);
      const box = checkbox(label, selected.has(index));
      const img = add(label, 'img', '', 'width:54px;height:48px;object-fit:contain;flex:none');
      img.alt = '';
      img.src = photo;
      const code = item.display_product_code || (String(item.product_code).includes('|') ? '' : item.product_code);
      const title = [code, (item.description || '').split('\n')[0]].filter(Boolean);
      add(label, 'span', (Number(index) + 1) + '. ' + [...new Set(title)].join(' · '),
        'overflow-wrap:anywhere;min-width:0');
      return [index, box];
    });
    function sync() {
      const n = boxes.filter(([, box]) => box.checked).length;
      count.textContent = 'Tümünü seç (' + n + '/' + boxes.length + ')';
      all.checked = n === boxes.length;
      all.indeterminate = n > 0 && n < boxes.length;
    }
    list.onchange = sync;
    all.onchange = () => {
      for (const [, box] of boxes) box.checked = all.checked;
      sync();
    };
    sync();
    const actions = add(body, 'div', '', 'display:flex;gap:10px;padding:12px 18px;justify-content:flex-end;flex-wrap:wrap');
    const button = 'border:0;border-radius:20px;cursor:pointer;padding:10px 18px;font:600 14px system-ui,sans-serif;';
    add(actions, 'button', 'Vazgeç', button + 'color:#234567;background:#edf3f7').onclick = () => dialog.close();
    add(actions, 'button', 'Uygula', button + 'color:white;background:#125c9a').onclick = () => dialog.close('apply');
    dialog.onclose = () => {
      dialog.remove();
      resolve(dialog.returnValue === 'apply'
        ? new Set(boxes.filter(([, box]) => box.checked).map(([i]) => i)) : null);
    };
    dialog.showModal();
  });


  let renderer;
  function loadRenderer() {
    if (typeof window.teklifRenderQuotePdf === 'function') return Promise.resolve();
    if (!renderer) {
      renderer = new Promise((resolve, reject) => {
        const script = document.createElement('script');
        script.src = '/quote-print-render-v9.js';
        script.async = true;
        script.onload = () => typeof window.teklifRenderQuotePdf === 'function'
          ? resolve() : reject(new Error('PDF modülü başlatılamadı.'));
        script.onerror = () => reject(new Error('PDF modülü yüklenemedi.'));
        document.head.appendChild(script);
      }).catch(error => { renderer = undefined; throw error; });
    }
    return renderer;
  }

  window.teklifQuotePrintData = async (id, expectedToken) => {
    if (!Number.isSafeInteger(id) || id <= 0) throw new Error('Geçerli bir teklif seçin.');
    const token = sessionToken();
    if (!token) throw new Error('Teklif çıktısı için oturum açın.');
    if (expectedToken != null && token !== expectedToken) throw new Error('Oturum değişti, çıktıyı yeniden açın.');
    const [quote, author, profile] = await Promise.all([
      read('quotes/' + id, token), read('quotes/' + id + '/print-author', token),
      read('company-profile/public', token), loadRenderer(),
    ]);
    if (quote.id !== id) throw new Error('Teklif numarası doğrulanamadı.');
    let brandLogoUrl = null;
    if (profile.logo_url) {
      const logo = new URL(profile.logo_url, location.origin);
      if (logo.origin === location.origin && logo.pathname === '/api/v1/company-profile/logo')
        brandLogoUrl = logo.pathname + logo.search;
    }
    if (author.is_gude_workspace && !brandLogoUrl) brandLogoUrl = '/gude-quote-logo-v7.png';
    const snapshotFields = ['company_name', 'contact_name', 'phone', 'email', 'address', 'tax_number', 'tax_office'];
    const snapshot = Object.fromEntries(snapshotFields.map(k => [k, quote['customer_' + k] || null]));
    let current = {};
    if (!snapshot.company_name && quote.customer_id) {
      const customer = await read('customers/' + Number(quote.customer_id), token);
      current = Object.fromEntries(snapshotFields.map(k => [k, customer[k] || null]));
    }
    const customer = Object.fromEntries(snapshotFields.map(k => [k, snapshot[k] || current[k] || null]));
    customer.id = quote.customer_id;
    if (!author.company_name) author.company_name = profile.display_name || null;
    const productImages = await productPhotos(quote.items || [], token);
    if (sessionToken() !== token) throw new Error('Oturum değişti, çıktıyı yeniden açın.');
    return {quote, customer, author, brandLogoUrl, productImages, company: {
      name: profile.display_name || author.company_name || '',
      display_name: profile.display_name || author.company_name || '',
    }};
  };
})();
