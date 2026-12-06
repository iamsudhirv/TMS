import { Controller } from "@hotwired/stimulus"

// Fades sections in as they scroll into view. Without JavaScript (or with reduced motion) everything is simply visible.
export default class extends Controller {
  connect() {
    if (!("IntersectionObserver" in window) || window.matchMedia("(prefers-reduced-motion: reduce)").matches) return

    this.element.classList.add("reveal-ready")
    this.observer = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) {
          entry.target.classList.add("is-visible")
          this.observer.unobserve(entry.target)
        }
      })
    }, { threshold: 0.12 })
    this.element.querySelectorAll("[data-reveal]").forEach((el) => this.observer.observe(el))
  }

  disconnect() { this.observer?.disconnect() }
}
