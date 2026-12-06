import { Controller } from "@hotwired/stimulus"
import { Modal } from "bootstrap"

// One "Add pull request" popup shared by every board card: the card's button says which task it is for.
export default class extends Controller {
  static targets = ["dialog", "form", "url", "key", "token"]

  open(event) {
    const { url, key } = event.params
    this.formTarget.action = url
    this.formTarget.reset()
    this.tokenTarget.value = document.querySelector("meta[name='csrf-token']")?.content || ""
    this.keyTarget.textContent = key
    this.modal = Modal.getOrCreateInstance(this.dialogTarget)
    this.dialogTarget.addEventListener("shown.bs.modal", () => this.urlTarget.focus(), { once: true })
    this.modal.show()
  }
}
