import { Controller } from "@hotwired/stimulus"

// Auto-submits a GET filter form (debounced for text inputs).
export default class extends Controller {
  static values = { delay: { type: Number, default: 300 } }

  submit() {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.element.requestSubmit(), this.delayValue)
  }

  disconnect() { clearTimeout(this.timer) }
}
