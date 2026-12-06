import { Controller } from "@hotwired/stimulus"

// Copies a value (e.g. a task key or link) to the clipboard and briefly confirms it.
export default class extends Controller {
  static values = { text: String }
  static targets = ["label"]

  async copy(event) {
    event.preventDefault()
    try {
      await navigator.clipboard.writeText(this.textValue)
      const label = this.hasLabelTarget ? this.labelTarget : this.element
      const original = label.textContent
      label.textContent = "Copied!"
      setTimeout(() => { label.textContent = original }, 1500)
    } catch (_error) { /* clipboard unavailable: nothing to do */ }
  }
}
