import { Controller } from "@hotwired/stimulus"

// Show more / show less for clamped text, and "Show more details" panels.
export default class extends Controller {
  static targets = ["body", "more", "label"]
  static values = { more: { type: String, default: "Show more" }, less: { type: String, default: "Show less" } }

  toggle(event) {
    event?.preventDefault()
    const open = this.element.classList.toggle("expanded")
    if (this.hasMoreTarget) this.moreTargets.forEach((el) => { el.hidden = !open })
    if (this.hasLabelTarget) this.labelTarget.textContent = open ? this.lessValue : this.moreValue
  }
}
