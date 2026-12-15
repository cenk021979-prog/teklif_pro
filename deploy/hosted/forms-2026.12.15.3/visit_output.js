// A single preview owns the selection and the temporary image data.
// The original files and visit are never edited.
class VisitOutputPhotos {
  constructor(screen) {
    this.screen = screen
    this.id = screen.a.c.a
    this.token = A.a7T()
    this.abort = new AbortController()
    this.rows = []
    this.excluded = new Set()
    this.revision = 0
  }

  valid() {
    return this.screen.c != null && this.token && this.token === A.a7T() &&
      !this.abort.signal.aborted && this.screen.a.c.a === this.id
  }

  async read(suffix) {
    if (!this.valid() || !Number.isSafeInteger(this.id) || this.id <= 0) throw Error()
    const timer = new AbortController()
    const stop = () => timer.abort()
    const handle = setTimeout(stop, 30000)
    this.abort.signal.addEventListener('abort', stop)
    try {
      const response = await fetch('/api/v1/visits/' + this.id + '/photos' + suffix, {
        headers: {Authorization: 'Bearer ' + this.token}, cache: 'no-store',
        mode: 'same-origin', redirect: 'error', signal: timer.signal
      })
      if (!response.ok || !this.valid()) throw Error()
      return await (suffix ? response.blob() : response.json())
    } finally {
      clearTimeout(handle)
      this.abort.signal.removeEventListener('abort', stop)
    }
  }

  async normalize(blob) {
    // Downscale large camera files, honour EXIF orientation and omit metadata.
    const url = URL.createObjectURL(blob)
    const image = new Image()
    try {
      image.src = url
      await image.decode()
      const canvas = document.createElement('canvas')
      const factor = Math.min(1, 1600 / Math.max(image.naturalWidth, image.naturalHeight))
      canvas.width = Math.max(1, Math.round(image.naturalWidth * factor))
      canvas.height = Math.max(1, Math.round(image.naturalHeight * factor))
      const ctx = canvas.getContext('2d')
      ctx.fillStyle = '#fff'
      ctx.fillRect(0, 0, canvas.width, canvas.height)
      ctx.drawImage(image, 0, 0, canvas.width, canvas.height)
      const jpeg = await new Promise(resolve => canvas.toBlob(resolve, 'image/jpeg', .86))
      return new Uint8Array(await jpeg.arrayBuffer())
    } finally {
      URL.revokeObjectURL(url)
    }
  }

  async load() {
    if (!this.listed) {
      const list = await this.read('')
      if (!Array.isArray(list) || !this.valid()) throw Error()
      const ids = new Set()
      this.rows = list.filter(p => p.visit_id === this.id && p.is_active !== false &&
        Number.isSafeInteger(p.id) && p.id > 0 && !ids.has(p.id) && ids.add(p.id))
        .map((p, i) => ({ id: p.id, label: 'Fotoğraf ' + (i + 1),
          caption: typeof p.caption === 'string' ? p.caption.trim() : '' }))
      this.listed = true
    }
    // Limit concurrent decoding and preserve server order.
    const pending = this.selected().filter(p => !p.bytes)
    const worker = async () => {
      while (pending.length && this.valid()) {
        const row = pending.shift()
        try {
          const blob = await this.read('/' + row.id + '/content')
          row.bytes = await this.normalize(blob)
        } catch (_) {
          row.bytes = null
        }
      }
    }
    await Promise.all([worker(),worker()])
  }

  selected() { return this.rows.filter(p => !this.excluded.has(p.id)) }

  async prepare() {
    this.busy = true
    this.message = ''
    try { await this.load() } catch (_) { this.listed = false }
    if (!this.valid()) this.message = 'Oturum değişti. Servis formunu yeniden açın.'
    else if (!this.listed) this.message = 'Fotoğraflar alınamadı. Yeniden deneyin veya fotoğrafsız devam edin.'
    else if (this.selected().some(p => !p.bytes)) this.message =
      'Bazı fotoğraflar yüklenemedi. Fotoğraflar bölümünden tekrar deneyin veya bu fotoğrafların işaretini kaldırın.'
    this.busy = false
    if (this.screen.c != null) this.screen.p(this.callback(() => {}))
    return new Uint8Array(0)
  }

  callback(fn) {
    const cb = new A.bmn(this.screen)
    cb.$0 = fn
    return cb
  }

  apply(excluded) {
    if (!this.valid()) return
    this.excluded = excluded
    this.revision++
    this.screen.p(new A.bmk(this.screen, this.screen.r))
  }

  choose() {
    if (this.busy || this.dialog || !this.valid()) return
    const draft = new Set(this.excluded)
    const urls = []
    function element(parent, name, text, css) {
      const el = document.createElement(name)
      if (text) el.textContent = text
      if (css) el.style.cssText = css
      parent.appendChild(el)
      return el
    }
    const dlg = this.dialog = element(document.body, 'dialog', '', 'width:min(620px,94vw);max-width:94vw;max-height:88dvh;overflow:auto;box-sizing:border-box;padding:18px;border:none;border-radius:16px;color:#18304d;background:white;box-shadow:0 20px 70px #112b4c55;font:15px/1.4 system-ui,sans-serif')
    dlg.setAttribute('aria-label','Servis fotoğrafları')
    element(dlg,'h2','Servis fotoğrafları','font-size:19px;margin:0')
    element(dlg,'p','İşaretini kaldırdığınız fotoğraflar yalnızca bu çıktıdan çıkar. Servis kaydında kalır.','margin:6px 0 14px;color:#455a72')
    if (this.message) element(dlg,'p',this.message,'color:#a04120')
    const grid = element(dlg,'div','','display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,148px),1fr));gap:10px')
    const count = element(dlg,'strong','','font-size:14px')
    let confirm
    const update = () => {
      count.textContent = this.rows.length ? (this.rows.length - draft.size) + ' / ' + this.rows.length + ' seçili' : ''
      if (confirm) confirm.textContent = !this.listed || this.rows.some(row=>!row.bytes && !draft.has(row.id)) ? 'Tekrar dene' : 'Uygula'
    }
    for (const row of this.rows) {
      const label = element(grid,'label','','display:flex;flex-direction:column;gap:6px;border:1px solid #ccd8e2;border-radius:10px;padding:9px;cursor:pointer;overflow-wrap:anywhere')
      const top = element(label,'span','','display:flex;align-items:center;gap:6px')
      const box = element(top,'input','','width:20px;height:20px;accent-color:#15599d;flex:none')
      box.type = 'checkbox'
      box.checked = !draft.has(row.id)
      element(top,'b',row.label)
      if (row.bytes) {
        const url = URL.createObjectURL(new Blob([row.bytes],{type:'image/jpeg'}))
        urls.push(url)
        const img = element(label,'img','','width:100%;height:115px;object-fit:contain;background:#eff4f8;border-radius:5px')
        img.src = url
        img.alt = ''
      } else element(label,'span','Yüklenemedi','color:#a04120')
      if (row.caption) element(label,'span',row.caption,'font-size:13px;white-space:pre-wrap')
      box.onchange = () => {
        if (box.checked) draft.delete(row.id)
        else draft.add(row.id)
        label.style.background = box.checked ? '#edf5ff' : '#fff'
        update()
      }
      box.onchange()
    }
    const footer = element(dlg,'div','','position:sticky;bottom:-18px;background:white;padding:14px 0;display:flex;flex-wrap:wrap;align-items:center;gap:10px;justify-content:flex-end')
    footer.appendChild(count)
    update()
    const button = (text, fn, primary) => {
      const el = element(footer,'button',text,'font:inherit;font-weight:600;cursor:pointer;padding:10px 14px;border:0;border-radius:9px;' + (primary ? 'background:#15599d;color:white' : 'background:#edf2f8;color:#18304d'))
      el.onclick = () => { dlg.close(); if (fn) fn() }
      return el
    }
    button('Vazgeç')
    if (!this.listed) button('Fotoğrafsız devam et', () => {
      this.listed = true
      this.rows = []
      this.apply(new Set())
    })
    confirm = button('Uygula', () => this.apply(draft), true)
    update()
    dlg.onclose = () => {
      for (const url of urls) URL.revokeObjectURL(url)
      dlg.remove()
      this.dialog = null
    }
    dlg.showModal()
  }

  dispose() {
    this.abort.abort()
    if (this.dialog) this.dialog.close()
    this.rows = []
  }
}
