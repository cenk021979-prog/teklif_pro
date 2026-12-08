const apiRoot = '/api/v1';
const moneyFormat = new Intl.NumberFormat('tr-TR', {
  minimumFractionDigits: 2,
  maximumFractionDigits: 2,
});

function token() {
  try {
    const sessionToken = sessionStorage.getItem('gude_session_token');
    if (sessionToken) return sessionToken;
    if (JSON.parse(localStorage.getItem('flutter.remember_login')) !== true) return null;
    const value = JSON.parse(localStorage.getItem('flutter.auth_token'));
    return typeof value === 'string' && value ? value : null;
  } catch {
    return null;
  }
}

async function request(path, payload) {
  const jwt = token();
  if (!jwt) throw new Error('Oturum açmanız gerekiyor.');
  const response = await fetch(apiRoot + path, {
    method: payload ? 'POST' : 'GET',
    headers: {
      Authorization: 'Bearer ' + jwt,
      ...(payload && { 'Content-Type': 'application/json' }),
    },
    body: payload ? JSON.stringify(payload) : undefined,
    redirect: 'error',
    cache: 'no-store',
  });
  const data = await response.json().catch(() => null);
  if (response.status === 401) throw new Error('Oturumunuz sona erdi. Tekrar giriş yapın.');
  if (response.status === 403) throw new Error('Bu işlem için yönetici veya muhasebe yetkisi gerekiyor.');
  if (!response.ok) throw new Error(
    typeof data?.detail === 'string' ? data.detail : 'İşlem tamamlanamadı. Bilgileri kontrol edip tekrar deneyin.',
  );
  return data;
}

function dateKey(date = new Date()) {
  return [date.getFullYear(), date.getMonth() + 1, date.getDate()]
    .map(part => String(part).padStart(2, '0')).join('-');
}

function dateLabel(value) {
  return typeof value === 'string' ? value.slice(0, 10).split('-').reverse().join('.') : '—';
}

function amount(value) {
  const normalized = value.trim().replace(',', '.');
  if (!/^\d+(\.\d{1,2})?$/.test(normalized) || !(Number(normalized) > 0)) {
    throw new Error('Sıfırdan büyük, en fazla iki ondalıklı bir tutar girin.');
  }
  return normalized;
}

function formatted(value) {
  return value != null && Number.isFinite(Number(value)) ? moneyFormat.format(Number(value)) : '—';
}

function documentStatus(row) {
  if (row.entry_type === 'reversal') return 'Ters kayıt';
  if (row.reversed) return 'Ters kayıtla kapatıldı';
  if (row.paid) return 'Ödendi';
  if (row.open_amount != null && Number(row.open_amount) === 0) return 'Mahsupla kapandı';
  return 'Açık';
}

function tag(name, text) {
  const element = document.createElement(name);
  if (text !== undefined) element.textContent = text;
  return element;
}

function table(title, headings, rows, empty) {
  const section = tag('section');
  section.append(tag('h2', title));
  if (!rows.length) {
    section.append(tag('p', empty));
    return section;
  }
  const wrapper = tag('div');
  wrapper.className = 'table-scroll';
  wrapper.tabIndex = 0;
  wrapper.setAttribute('role', 'region');
  wrapper.setAttribute('aria-label', title);
  const tableElement = tag('table');
  wrapper.append(tableElement);
  section.append(wrapper);
  const heading = tableElement.createTHead().insertRow();
  for (const label of headings) {
    const th = tag('th', label);
    th.scope = 'col';
    heading.append(th);
  }
  const body = tableElement.createTBody();
  for (const row of rows) {
    const tr = body.insertRow();
    for (const value of row) {
      const td = tr.insertCell();
      if (value instanceof HTMLElement) td.append(value);
      else td.textContent = value ?? '—';
    }
  }
  return section;
}

function selectRecord(field, id) {
  const button = tag('button', String(id));
  button.type = 'button';
  button.setAttribute('aria-label', `${id} numaralı kaydı mahsup için seç`);
  button.addEventListener('click', () => {
    document.querySelector('#settlement-details').open = true;
    const input = document.querySelector(`#settlement [name="${field}"]`);
    input.value = id;
    input.focus();
  });
  return button;
}

function render(report) {
  document.querySelector('#report').replaceChildren(
    table('Ay toplamları', ['Para birimi', 'Gider belgeleri', 'Verilen avans', 'Mahsup', 'Açık avans'],
      report.totals.map(row => [
        row.currency, formatted(row.document_total), formatted(row.advance_issued),
        formatted(row.advance_settled), formatted(row.advance_balance),
      ]), 'Bu ay için gider veya avans kaydı bulunamadı.'),
    table('Fiş ve faturalar', ['Kayıt no', 'Tarih', 'Tür', 'Tedarikçi', 'Belge no', 'Para birimi', 'Tutar', 'Güncel ödeme durumu', 'Açık tutar'],
      report.documents.map(row => [
        row.entry_type !== 'reversal' && !row.reversed && Number(row.open_amount) > 0
          ? selectRecord('document_id', row.id) : String(row.id),
        dateLabel(row.date), row.document_kind === 'receipt' ? 'Fiş' : 'Fatura',
        row.supplier, row.number, row.currency, formatted(row.amount),
        documentStatus(row),
        formatted(row.open_amount),
      ]), 'Bu ay için fiş veya fatura bulunamadı.'),
    table('Verilen avanslar', ['Kayıt no', 'Tarih', 'Alıcı', 'Para birimi', 'Verilen', 'Mahsup', 'Açık tutar'],
      report.advances.map(row => [
        Number(row.balance) > 0 ? selectRecord('advance_id', row.id) : String(row.id),
        dateLabel(row.date), row.recipient, row.currency, formatted(row.amount),
        formatted(row.settled), formatted(row.balance),
      ]), 'Avans kaydı bulunamadı.'),
  );
}

const month = document.querySelector('#report-month');
const refresh = document.querySelector('#refresh');
const reportStatus = document.querySelector('#report-status');
let loadNumber = 0;

async function loadReport() {
  const serial = ++loadNumber;
  document.querySelector('#report').replaceChildren();
  refresh.disabled = true;
  reportStatus.textContent = 'Rapor yükleniyor…';
  try {
    if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(month.value)) throw new Error('Rapor ayını seçin.');
    const result = await request('/accounting/monthly-expenses?month=' + encodeURIComponent(month.value));
    if (serial !== loadNumber) return;
    render(result);
    reportStatus.textContent = '';
  } catch (error) {
    if (serial === loadNumber) reportStatus.textContent = error.message;
  } finally {
    if (serial === loadNumber) refresh.disabled = false;
  }
}

function bindForm(id, resource, convert, message) {
  const form = document.getElementById(id);
  const submit = form.querySelector('button');
  const status = form.querySelector('[role=status]');
  let pending = null;
  form.elements.date.value = dateKey();
  form.addEventListener('submit', async event => {
    event.preventDefault();
    submit.disabled = true;
    status.textContent = '';
    try {
      const data = Object.fromEntries(new FormData(form));
      const fields = { ...convert(data), date: data.date, amount: amount(data.amount) };
      const values = JSON.stringify(fields);
      if (pending?.values !== values) pending = { values, key: crypto.randomUUID() };
      await request('/accounting/' + resource, { ...fields, idempotency_key: pending.key });
      pending = null;
      form.reset();
      form.elements.date.value = dateKey();
      status.textContent = message;
      month.value = fields.date.slice(0, 7);
      await loadReport();
    } catch (error) {
      status.textContent = error.message;
    } finally {
      submit.disabled = false;
    }
  });
}

async function start() {
  const access = document.querySelector('#access');
  try {
    const user = await request('/auth/me');
    if (!user?.roles?.some(role => role === 'admin' || role === 'accounting')) {
      throw new Error('Aylık giderler için yönetici veya muhasebe yetkisi gerekiyor.');
    }
    access.hidden = true;
    document.querySelector('#workspace').hidden = false;
    month.value = dateKey().slice(0, 7);
    month.addEventListener('change', loadReport);
    refresh.addEventListener('click', loadReport);
    bindForm('advance', 'cash-advances', data => {
      const recipient = data.recipient.trim();
      if (!recipient) throw new Error('Avans verilen kişiyi girin.');
      return { recipient, currency: data.currency };
    }, 'Avans kaydedildi.');
    bindForm('settlement', 'advance-settlements', data => ({
      advance_id: Number(data.advance_id),
      document_id: Number(data.document_id),
    }), 'Avans mahsup edildi.');
    await loadReport();
  } catch (error) {
    access.textContent = error.message;
  }
}

start();
