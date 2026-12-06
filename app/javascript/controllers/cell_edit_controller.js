import { Controller } from "@hotwired/stimulus"

// Click a value in a table row to edit it in place. It saves over fetch (JSON) when the field changes or loses focus, then
// shows what the server stored; Esc or an unchanged value puts the original back, and a refused value shows the reason.
export default class extends Controller {
  static targets = ["display", "text", "input"]
  static values = { url: String, field: String, value: String, label: String }

  edit() {
    this.displayTarget.hidden = true
    this.inputTarget.hidden = false
    this.inputTarget.value = this.valueValue
    this.saving = false
    this.inputTarget.focus()
    if (this.inputTarget.select) this.inputTarget.select()
  }

  cancel(event) {
    event?.preventDefault()
    this.saving = true // ignore the blur that follows
    this.close()
  }

  async save(event) {
    if (event?.type === "keydown") event.preventDefault()
    if (this.saving) return
    const value = this.inputTarget.value
    if (value === this.valueValue) return this.close()

    this.saving = true
    this.inputTarget.disabled = true
    try {
      const response = await fetch(this.urlValue, {
        method: "PATCH",
        headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content },
        body: JSON.stringify({ field: this.fieldValue, task: { [this.fieldValue]: value } })
      })
      const result = await response.json().catch(() => ({}))
      if (response.ok && result.ok) {
        this.valueValue = result.value ?? value
        this.textTarget.innerHTML = result.html
        this.element.closest("td")?.classList.toggle("text-danger", this.fieldValue === "due_date" && result.overdue === true)
      } else {
        this.notify(result.error || `Couldn't save the ${this.labelValue.toLowerCase()}.`)
      }
    } catch (_error) {
      this.notify(`Couldn't save the ${this.labelValue.toLowerCase()}. Check your connection.`)
    } finally {
      this.inputTarget.disabled = false
      this.close()
    }
  }

  close() {
    this.inputTarget.hidden = true
    this.displayTarget.hidden = false
    this.displayTarget.focus()
  }

  notify(message) {
    const el = document.createElement("div")
    el.className = "alert alert-danger shadow-sm cell-edit-toast"
    el.setAttribute("role", "alert")
    el.textContent = message
    document.body.appendChild(el)
    setTimeout(() => el.remove(), 5000)
  }
}
