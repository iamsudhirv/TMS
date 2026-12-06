import { Controller } from "@hotwired/stimulus"

// Monthly / yearly switch on the pricing page. The switch (buttons) and the plan cards (prices) are two controller
// instances, so the buttons announce the choice on the page and the prices listen for it.
export default class extends Controller {
  static targets = ["button", "price"]
  static values = { sync: Boolean }
  static classes = ["active"]

  connect() {
    if (this.syncValue) {
      this.listener = (event) => this.show(event.detail.period)
      document.addEventListener("billing:change", this.listener)
    }
  }

  disconnect() { if (this.listener) document.removeEventListener("billing:change", this.listener) }

  select(event) {
    const period = event.currentTarget.dataset.period
    this.buttonTargets.forEach((button) => {
      const on = button.dataset.period === period
      button.classList.toggle(this.activeClass, on)
      button.setAttribute("aria-pressed", on)
    })
    document.dispatchEvent(new CustomEvent("billing:change", { detail: { period } }))
  }

  show(period) {
    this.priceTargets.forEach((price) => { price.hidden = price.dataset.period !== period })
  }
}
