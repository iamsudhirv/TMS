import { Controller } from "@hotwired/stimulus"
import { Modal } from "bootstrap"

// One "Assign QA" popup for the whole board. It opens from a card's "No QA assigned" chip, right after a card is dragged
// into Ready for QA without a tester (board:qa-needed), or on page load when the "Move to" select did the same.
export default class extends Controller {
  static targets = ["dialog", "form", "key", "token", "member"]
  static values = { openUrl: String, openKey: String }

  connect() {
    // Skipping a prompt that came from a drag leaves the card in Ready for QA, so reload to show its "No QA assigned" chip.
    this.onHidden = () => { if (this.reloadOnSkip) { this.reloadOnSkip = false; window.location.reload() } }
    this.dialogTarget.addEventListener("hidden.bs.modal", this.onHidden)
    if (this.openUrlValue) this.show(this.openUrlValue, this.openKeyValue)
  }

  disconnect() { this.dialogTarget.removeEventListener("hidden.bs.modal", this.onHidden) }

  open(event) { this.show(event.params.url, event.params.key) }

  prompt(event) { this.show(event.detail.url, event.detail.key, true) }

  show(url, key, reloadOnSkip = false) {
    this.reloadOnSkip = reloadOnSkip
    this.formTarget.action = url
    this.formTarget.reset()
    this.tokenTarget.value = document.querySelector("meta[name='csrf-token']")?.content || ""
    this.keyTarget.textContent = key
    this.modal = Modal.getOrCreateInstance(this.dialogTarget)
    this.dialogTarget.addEventListener("shown.bs.modal", () => this.memberTarget.focus(), { once: true })
    this.modal.show()
  }
}
