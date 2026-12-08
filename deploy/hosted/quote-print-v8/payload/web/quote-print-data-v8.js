(() => {
  'use strict';
  function sessionToken() {
    const tab = sessionStorage.getItem('gude_session_token');
    if (tab) return tab;
    if (JSON.parse(localStorage.getItem('flutter.remember_login')) !== true) return null;
    return JSON.parse(localStorage.getItem('flutter.auth_token'));
  }

  async function read(path, token) {
    const response = await fetch('/api/v1/' + path, {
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

  let renderer;
  function loadRenderer() {
    if (typeof window.teklifRenderQuotePdf === 'function') return Promise.resolve();
    if (!renderer) {
      renderer = new Promise((resolve, reject) => {
        const script = document.createElement('script');
        script.src = '/quote-print-render-v8.js';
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
    if (sessionToken() !== token) throw new Error('Oturum değişti, çıktıyı yeniden açın.');
    return {quote, customer, author, brandLogoUrl, company: {
      name: profile.display_name || author.company_name || '',
      display_name: profile.display_name || author.company_name || '',
    }};
  };
})();
