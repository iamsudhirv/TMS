import { Controller } from "@hotwired/stimulus"

// New/edit epic form: mirrors the name, description, colour and dates into the live preview card.
export default class extends Controller {
  static targets = ["name", "description", "color", "start", "due", "chip", "title", "summary", "dates"]
  static values = { fallback: { type: String, default: "Epic name" } }

  connect() { this.update() }

  update() {
    const name = this.nameTarget.value.trim()
    const description = this.descriptionTarget.value.trim()
    this.titleTarget.textContent = name || this.fallbackValue
    this.summaryTarget.textContent = description ? this.truncate(description, 110) : "Your description shows here."

    const colour = this.colorTargets.find((radio) => radio.checked)?.value || "indigo"
    this.chipTarget.className = this.chipTarget.className.replace(/\bchip-[a-z]+\b/g, "").trim() + ` chip-${colour}`

    this.dueTarget.min = this.startTarget.value || ""
    this.datesTarget.textContent = this.dateRange(this.startTarget.value, this.dueTarget.value)
  }

  truncate(text, length) { return text.length > length ? `${text.slice(0, length - 1).trimEnd()}…` : text }

  dateRange(start, due) {
    if (!start && !due) return "No dates set"
    const fmt = (iso) => new Date(`${iso}T00:00:00`).toLocaleDateString(undefined, { day: "2-digit", month: "short", year: "numeric" })
    if (start && due) {
      const days = Math.round((new Date(`${due}T00:00:00`) - new Date(`${start}T00:00:00`)) / 86400000) + 1
      return days > 0 ? `${fmt(start)} → ${fmt(due)} · ${days} day${days === 1 ? "" : "s"}` : "Due date is before the start date"
    }
    return start ? `Starts ${fmt(start)}` : `Due ${fmt(due)}`
  }
}
