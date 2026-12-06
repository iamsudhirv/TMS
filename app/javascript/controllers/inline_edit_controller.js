import { Controller } from "@hotwired/stimulus"

// Click-to-edit: swaps a read-only view for a form (title, description) and back. Works without a round trip.
export default class extends Controller {
  static targets = ["view", "form", "input"]

  edit(event) {
    event?.preventDefault()
    this.viewTargets.forEach((el) => { el.hidden = true })
    this.formTarget.hidden = false
    this.inputTarget.focus()
    const length = this.inputTarget.value.length
    this.inputTarget.setSelectionRange?.(length, length)
  }

  cancel(event) {
    event?.preventDefault()
    this.formTarget.hidden = true
    this.viewTargets.forEach((el) => { el.hidden = false })
    this.formTarget.reset()
  }

  keydown(event) {
    if (event.key === "Escape") this.cancel(event)
    if (event.key === "Enter" && (event.metaKey || event.ctrlKey)) this.formTarget.requestSubmit()
  }
}
