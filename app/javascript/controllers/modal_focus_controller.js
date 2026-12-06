import { Controller } from "@hotwired/stimulus"

// Puts the cursor in the popup's first field as soon as it has opened.
export default class extends Controller {
  connect() {
    this.focus = () => this.element.querySelector("input:not([type=hidden]):not([type=file]), textarea, select")?.focus()
    this.element.addEventListener("shown.bs.modal", this.focus)
  }

  disconnect() { this.element.removeEventListener("shown.bs.modal", this.focus) }
}
