import { Controller } from "@hotwired/stimulus"

// Collapsible sidebar. Desktop: collapse to icons (remembered). Mobile: slide-over.
export default class extends Controller {
  static targets = ["root"]
  static classes = ["collapsed", "open"]

  connect() {
    try {
      if (localStorage.getItem("sidebar-collapsed") === "1") this.rootTarget.classList.add(this.collapsedClass)
    } catch (_) { /* storage unavailable */ }
  }

  toggle() {
    if (window.matchMedia("(max-width: 991.98px)").matches) {
      this.rootTarget.classList.toggle(this.openClass)
    } else {
      const collapsed = this.rootTarget.classList.toggle(this.collapsedClass)
      try { localStorage.setItem("sidebar-collapsed", collapsed ? "1" : "0") } catch (_) { /* ignore */ }
    }
  }

  close() { this.rootTarget.classList.remove(this.openClass) }
}
