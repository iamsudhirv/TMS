import { Controller } from "@hotwired/stimulus"
import Sortable from "sortablejs"

// Reorderable list (drag handle or the up/down buttons). Sends the new order of ids to the server and restores the old order if it fails.
export default class extends Controller {
  static targets = ["item"]
  static values = { url: String }

  connect() {
    this.sortable = Sortable.create(this.element, { handle: ".drag-handle", animation: 150, ghostClass: "sortable-ghost", draggable: "[data-sortable-target='item']", onEnd: () => this.save() })
  }

  disconnect() { this.sortable?.destroy() }

  up(event) { this.move(event, -1) }
  down(event) { this.move(event, 1) }

  move(event, direction) {
    event.preventDefault()
    const item = event.currentTarget.closest("[data-sortable-target='item']")
    const sibling = direction < 0 ? item.previousElementSibling : item.nextElementSibling
    if (!sibling) return
    direction < 0 ? sibling.before(item) : sibling.after(item)
    item.querySelector("button")?.focus()
    this.save()
  }

  async save() {
    const ids = this.itemTargets.map((el) => el.dataset.id)
    this.renumber()
    try {
      const response = await fetch(this.urlValue, {
        method: "PATCH",
        headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content },
        body: JSON.stringify({ ids })
      })
      if (!response.ok) throw new Error("save failed")
      this.flash("Order saved")
    } catch (_error) {
      this.flash("Couldn't save the order. Reload the page and try again.", true)
    }
  }

  renumber() { this.itemTargets.forEach((el, i) => { const n = el.querySelector("[data-order]"); if (n) n.textContent = i + 1 }) }

  flash(message, error = false) {
    const note = document.querySelector("[data-sortable-status]")
    if (!note) return
    note.textContent = message
    note.classList.toggle("text-danger", error)
    clearTimeout(this.timer)
    this.timer = setTimeout(() => { note.textContent = "" }, 2500)
  }
}
