import { Controller } from "@hotwired/stimulus"
import { Toast } from "bootstrap"

export default class extends Controller {
  connect() {
    this.toast = Toast.getOrCreateInstance(this.element, { delay: 5000 })
    this.toast.show()
    this.element.addEventListener("hidden.bs.toast", () => this.element.remove(), { once: true })
  }

  disconnect() { this.toast?.dispose() }
}
