import { Modal } from "bootstrap"

// Replaces the browser's confirm() for data-turbo-confirm with a Bootstrap modal.
export function installConfirmDialog() {
  const ask = (message) =>
    new Promise((resolve) => {
      const el = document.getElementById("confirm-modal")
      if (!el) return resolve(window.confirm(message))

      el.querySelector("[data-confirm-message]").textContent = message
      const modal = Modal.getOrCreateInstance(el)
      const ok = el.querySelector("[data-confirm-ok]")
      let answered = false
      const finish = (value) => {
        if (answered) return
        answered = true
        ok.removeEventListener("click", onOk)
        el.removeEventListener("hidden.bs.modal", onHide)
        resolve(value)
      }
      const onOk = () => { finish(true); modal.hide() }
      const onHide = () => finish(false)
      ok.addEventListener("click", onOk)
      el.addEventListener("hidden.bs.modal", onHide)
      modal.show()
    })

  if (window.Turbo.config?.forms) window.Turbo.config.forms.confirm = ask
  else window.Turbo.setConfirmMethod(ask)
}
