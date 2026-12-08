const apiRoot = '/api/v1';
const moneyFormat = new Intl.NumberFormat('tr-TR', {
  minimumFractionDigits: 2,
  maximumFractionDigits: 4,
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
  if (!response.ok) throw Object.assign(new Error(
    typeof data?.detail === 'string' ? data.detail : 'İşlem tamamlanamadı. Bilgileri kontrol edip tekrar deneyin.',
  ), { status: response.status });
  return data;
}

function dateKey(date = new Date()) {
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Europe/Istanbul', year: 'numeric', month: '2-digit', day: '2-digit',
  }).formatToParts(date);
  return ['year', 'month', 'day'].map(key => parts.find(part => part.type === key).value).join('-');
}

function dateLabel(value) {
  return typeof value === 'string' ? value.slice(0, 10).split('-').reverse().join('.') : '—';
}

function amount(value, precision) {
  const normalized = value.trim().replace(',', '.');
  if (!/^\d+(\.\d{1,4})?$/.test(normalized) || (normalized.split('.')[1] || '').length > precision || !(Number(normalized) > 0)) {
    throw new Error(`Sıfırdan büyük, en fazla ${precision} ondalıklı bir tutar girin.`);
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

const settlement = document.querySelector('#settlement');
const choices = settlement.elements;
const maxButton = document.querySelector('#limit');
const optionStatus = document.querySelector('#options-status');
let available = null;
let reportData = null;
let optionsNumber = 0;
let posting = false;

function selectedPair() {
  return {
    advance: available?.advanceById.get(choices.advance_id.value),
    document: available?.documentById.get(choices.document_id.value),
  };
}

function maximum() {
  const { advance, document } = selectedPair();
  if (!advance || !document || advance.currency !== document.currency || available.on !== choices.date.value) return null;
  return Number(advance.balance) < Number(document.open_amount) ? advance.balance : document.open_amount;
}

function optionLabel(row) {
  const name = row.recipient ?? [row.document_kind === 'receipt' ? 'Fiş' : 'Fatura', row.number, row.supplier].filter(Boolean).join(' · ');
  return `#${row.id} · ${name} · ${dateLabel(row.date)} · ${formatted(row.balance ?? row.open_amount)} ${row.currency}`;
}

function fillSelect(select, records, value, prompt) {
  const fragment = document.createDocumentFragment();
  fragment.append(new Option(prompt, ''));
  for (const row of records) fragment.append(new Option(optionLabel(row), String(row.id)));
  select.replaceChildren(fragment);
  select.value = Array.from(select.options).some(option => option.value === value) ? value : '';
  select.disabled = !records.length || posting;
}

function updateChoices(advanceId = choices.advance_id.value, documentId = choices.document_id.value) {
  const advances = available?.advances ?? [];
  const docs = available?.documents ?? [];
  const advance = advances.find(row => String(row.id) === advanceId);
  const doc = docs.find(row => String(row.id) === documentId && (!advance || advance.currency === row.currency));
  const matchingAdvances = doc ? advances.filter(row => row.currency === doc.currency) : advances;
  const matchingDocs = advance ? docs.filter(row => row.currency === advance.currency) : docs;
  fillSelect(choices.advance_id, matchingAdvances, advanceId, 'Avans seçin');
  fillSelect(choices.document_id, matchingDocs, doc ? documentId : '', 'Fiş veya fatura seçin');
  const cap = maximum();
  const pair = selectedPair();
  maxButton.textContent = cap ? `En fazla ${formatted(cap)} ${pair.advance.currency}` : 'En fazla';
  maxButton.disabled = !cap || posting;
  settlement.querySelector('[type=submit]').disabled = !cap || posting;
  if (available) {
    const message = !matchingAdvances.length ? 'Bu seçim için açık avans bulunamadı.'
      : !matchingDocs.length ? 'Bu seçim için açık, ödenmemiş belge bulunamadı.' : '';
    optionStatus.textContent = [pair.advance && optionLabel(pair.advance), pair.document && optionLabel(pair.document), message].filter(Boolean).join(' / ');
  }
}

async function loadOptions() {
  const serial = ++optionsNumber;
  const on = choices.date.value;
  const previous = [choices.advance_id.value, choices.document_id.value];
  available = null;
  updateChoices();
  optionStatus.textContent = on ? 'Açık kayıtlar yükleniyor…' : 'Mahsup tarihini seçin.';
  if (reportData) render(reportData);
  if (!on) return;
  try {
    const result = await request('/accounting/settlement-options?on=' + encodeURIComponent(on));
    if (serial !== optionsNumber || on !== choices.date.value) return;
    if (result?.on !== on || !Array.isArray(result.advances) || !Array.isArray(result.documents)) throw new Error('Açık kayıtlar alınamadı. Yenile düğmesiyle tekrar deneyin.');
    const index = rows => new Map(rows.map(row => [String(row.id), row]));
    available = { ...result, advanceById: index(result.advances), documentById: index(result.documents) };
    updateChoices(...previous);
    if (reportData) render(reportData);
  } catch (error) {
    if (serial === optionsNumber) optionStatus.textContent = error.message;
  }
}

function selectRecord(field, id) {
  const rows = field === 'advance_id' ? available?.advanceById : available?.documentById;
  const chosen = rows?.get(String(id));
  if (!chosen) return String(id);
  const button = tag('button', String(id));
  button.type = 'button';
  button.setAttribute('aria-label', `${id} numaralı kaydı mahsup için seç`);
  button.addEventListener('click', () => {
    document.querySelector('#settlement-details').open = true;
    choices.amount.value = '';
    const pair = selectedPair();
    if (field === 'advance_id') updateChoices(String(id), pair.document?.currency === chosen.currency ? choices.document_id.value : '');
    else updateChoices(pair.advance?.currency === chosen.currency ? choices.advance_id.value : '', String(id));
    choices[field].focus();
  });
  return button;
}

function summary(row, monthKey) {
  const section = tag('section');
  section.className = 'totals-group';
  section.append(tag('h2', `${monthKey.slice(5)}.${monthKey.slice(0,4)} · ${row.currency}`));
  const list = tag('dl');
  for (const [key, label] of [
    ['document_total', 'Ayın net belge gideri'], ['advance_issued', 'Ay içinde verilen avans'],
    ['advance_settled', 'Ayın net mahsubu'], ['advance_balance', 'Ay sonu açık avans'],
  ]) {
    const card = tag('div');
    card.append(tag('dt', label), tag('dd', formatted(row[key]) + ' ' + row.currency));
    list.append(card);
  }
  section.append(list);
  return section;
}

function render(report) {
  document.querySelector('#totals').replaceChildren(...(report.totals.length
    ? report.totals.map(row => summary(row, report.month || month.value))
    : [tag('p', 'Bu ay için gider veya avans kaydı bulunamadı.')]));
  document.querySelector('#report').replaceChildren(
    table('Fiş ve faturalar', ['Kayıt no', 'Tarih', 'Tür', 'Tedarikçi', 'Belge no', 'Para birimi', 'Tutar', 'Güncel ödeme durumu', 'Güncel açık tutar'],
      report.documents.map(row => [
        row.entry_type !== 'reversal' && !row.reversed && Number(row.open_amount) > 0
          ? selectRecord('document_id', row.id) : String(row.id),
        dateLabel(row.date), row.document_kind === 'receipt' ? 'Fiş' : 'Fatura',
        row.supplier, row.number, row.currency, formatted(row.amount),
        documentStatus(row),
        formatted(row.open_amount),
      ]), 'Bu ay için fiş veya fatura bulunamadı.'),
    table('Verilen avanslar', ['Kayıt no', 'Tarih', 'Alıcı', 'Para birimi', 'Verilen', 'Ay sonuna kadar mahsup', 'Ay sonu açık tutar'],
      report.advances.map(row => [
        selectRecord('advance_id', row.id),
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
  reportData = null;
  document.querySelector('#totals').replaceChildren();
  document.querySelector('#report').replaceChildren();
  refresh.disabled = true;
  reportStatus.textContent = 'Rapor yükleniyor…';
  try {
    if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(month.value)) throw new Error('Rapor ayını seçin.');
    const result = await request('/accounting/monthly-expenses?month=' + encodeURIComponent(month.value));
    if (serial !== loadNumber) return;
    reportData = result;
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
  const submit = form.querySelector('[type=submit]');
  const status = form.querySelector('p[role=status]:last-child');
  const isSettlement = form === settlement;
  let pending = null;
  form.elements.date.value = dateKey();
  form.addEventListener('submit', async event => {
    event.preventDefault();
    if (submit.disabled) return;
    submit.disabled = true;
    status.textContent = '';
    try {
      const data = Object.fromEntries(new FormData(form));
      const fields = { ...convert(data), date: data.date, amount: amount(data.amount, isSettlement ? 4 : 2) };
      if (isSettlement) {
        const cap = maximum();
        if (!cap || Number(fields.amount) > Number(cap)) throw new Error('Mahsup tutarı seçilen avans veya belgenin açık tutarını aşıyor.');
        posting = true;
        updateChoices();
      }
      const values = JSON.stringify(fields);
      if (pending?.values !== values) pending = { values, key: crypto.randomUUID() };
      await request('/accounting/' + resource, { ...fields, idempotency_key: pending.key });
      pending = null;
      form.reset();
      form.elements.date.value = dateKey();
      status.textContent = message;
      month.value = fields.date.slice(0, 7);
      await Promise.all([loadReport(), loadOptions()]);
    } catch (error) {
      status.textContent = error.message;
      if (isSettlement && error.status === 409) await loadOptions();
    } finally {
      if (isSettlement) {
        posting = false;
        updateChoices();
      } else submit.disabled = false;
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
    refresh.addEventListener('click', () => Promise.all([loadReport(), loadOptions()]));
    choices.date.addEventListener('change', () => {
      choices.amount.value = '';
      loadOptions();
    });
    document.querySelector('#today').addEventListener('click', () => {
      choices.date.value = dateKey();
      choices.amount.value = '';
      loadOptions();
    });
    for (const select of [choices.advance_id, choices.document_id]) {
      select.addEventListener('change', () => {
        choices.amount.value = '';
        updateChoices();
      });
    }
    maxButton.addEventListener('click', () => {
      const cap = maximum();
      if (cap) choices.amount.value = String(cap).replace('.', ',');
    });
    bindForm('advance', 'cash-advances', data => {
      const recipient = data.recipient.trim();
      if (!recipient) throw new Error('Avans verilen kişiyi girin.');
      return { recipient, currency: data.currency };
    }, 'Avans kaydedildi.');
    bindForm('settlement', 'advance-settlements', data => ({
      advance_id: Number(data.advance_id),
      document_id: Number(data.document_id),
    }), 'Avans mahsup edildi.');
    await Promise.all([loadReport(), loadOptions()]);
  } catch (error) {
    access.textContent = error.message;
  }
}

start();
