// Hosted companion of FrequentForms. Invoke only from a mounted Flutter list.
function formActivityButton(context,kind) {
  const action = new A.bcG(context)
  action.$0 = () => {
    const token = A.a7T()
    if (!token || document.querySelector('#edit-ranking')) return
    const dialog = document.createElement('dialog')
    dialog.id = 'edit-ranking'
    dialog.lang = 'tr'
    dialog.setAttribute('aria-labelledby','edit-ranking-title')
    dialog.innerHTML = `<style>
      #edit-ranking{font:15px system-ui,sans-serif;background:#fff;color:#162b46;border:0;
        box-shadow:0 18px 64px #0d27544d;width:min(480px,92vw);max-width:92vw;max-height:82dvh;
        margin:auto;border-radius:18px;padding:18px;box-sizing:border-box;overflow:auto}
      #edit-ranking::backdrop{background:#10284877}
      #edit-ranking header{display:flex;align-items:center;justify-content:space-between;gap:10px}
      #edit-ranking strong{font-size:19px}
      #edit-ranking button{font:inherit;cursor:pointer;border:none;background:#eff5fb;color:#134d94;
        border-radius:10px;padding:12px;text-align:left;overflow-wrap:anywhere}
      #edit-ranking section button{width:100%;display:flex;align-items:center;justify-content:space-between;
        margin:6px 0;gap:10px}
      #edit-ranking button:hover,#edit-ranking button:focus-visible{background:#deecfc}
      #edit-ranking small{display:block;color:#465c76;margin-top:4px}
      #edit-ranking b{white-space:nowrap;font-size:14px}
      #edit-ranking p{color:#465c76;margin:12px 0;font-size:14px}
    </style><header><strong id="edit-ranking-title"></strong><button type="button">Kapat</button></header>
    <p>Düzenlemek için açılma sayısına göre sıralanır.</p><section aria-live="polite"></section>`
    dialog.querySelector('strong').textContent = kind==='quotes'?'Sık düzenlenen 10 teklif':'Sık düzenlenen 10 servis formu'
    const list = dialog.querySelector('section')
    dialog.querySelector('button').onclick = () => dialog.close()
    const dismiss = () => dialog.close()
    window.addEventListener('hashchange',dismiss)
    dialog.onclose = () => {window.removeEventListener('hashchange',dismiss); dialog.remove()}
    document.body.append(dialog)
    dialog.showModal()
    async function load() {
      list.textContent = 'Yükleniyor…'
      try {
        const response = await fetch('/api/v1/form-activity/'+kind,{headers:{Authorization:'Bearer '+token},cache:'no-store'})
        if (!response.ok) throw Error()
        const rows = await response.json()
        if (!dialog.open || token!==A.a7T()) return dialog.close()
        list.textContent = rows.length?'':'Henüz düzenleme için açılan kayıt yok.'
        for(const row of rows) {
          if (!Number.isSafeInteger(row.id) || row.id<=0) continue
          const button = document.createElement('button')
          const label = document.createElement('span')
          label.textContent = row.title || row.code
          const sub = document.createElement('small')
          sub.textContent = [row.code,kind==='quotes'?row.customer:null].filter(Boolean).join(' · ')
          const count = document.createElement('b')
          count.textContent = row.count+' kez'
          label.append(sub)
          button.append(label,count)
          button.onclick = () => {
            dialog.close()
            if(context.e!=null && token===A.a7T()) A.aP(context).b0('/'+kind+'/'+row.id+'/edit',null)
          }
          list.append(button)
        }
      } catch (_) {
        list.textContent = 'Liste alınamadı. '
        const retry = document.createElement('button')
        retry.textContent = 'Yeniden dene'
        retry.onclick = load
        list.append(retry)
      }
    }
    load()
  }
  return A.cN(null,null,null,new A.ai(B.pi,null,null,null,null),null,null,action,null,null,null,'Sık düzenlenenler')
}
function countFormOpen(state,kind,id) {
  const token = A.a7T()
  if(!token || state.countedForm===id || !(id>0)) return
  state.countedForm = id
  fetch('/api/v1/form-activity/'+kind+'/'+id,{method:'POST',headers:{Authorization:'Bearer '+token}}).catch(()=>{})
}
