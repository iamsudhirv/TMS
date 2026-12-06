import { Controller } from "@hotwired/stimulus"

// Live preview chip for the "add" forms: shows the typed name in the chosen colour.
export default class extends Controller {
  static targets = ["name", "chip"]
  static values = { fallback: { type: String, default: "Preview" } }

  connect() { this.update() }

  update() {
    const colour = this.element.querySelector("input[type=radio]:checked")?.value || "indigo"
    this.chipTarget.textContent = this.nameTarget.value.trim() || this.fallbackValue
    this.chipTarget.className = this.chipTarget.className.replace(/\bchip-[a-z]+\b/g, "").trim() + ` chip-${colour}`
  }
}
