import { Controller } from "@hotwired/stimulus"

// Activity filter: All / Comments / History / Work log. Sections stay in the page; buttons just show or hide them.
export default class extends Controller {
  static targets = ["button", "pane", "current"]

  select(event) {
    const kind = event.currentTarget.dataset.kind
    this.buttonTargets.forEach((b) => {
      const active = b.dataset.kind === kind
      b.classList.toggle("active", active)
      b.setAttribute("aria-pressed", active)
    })
    this.paneTargets.forEach((pane) => { pane.hidden = !(kind === "all" || pane.dataset.kind === kind) })
    if (this.hasCurrentTarget) this.currentTarget.textContent = event.currentTarget.dataset.label
  }
}
