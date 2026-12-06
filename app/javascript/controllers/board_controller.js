import { Controller } from "@hotwired/stimulus"
import Sortable from "sortablejs"

// Kanban drag-and-drop. The server decides whether a move is allowed; a refused move snaps the card back.
export default class extends Controller {
  static targets = ["column", "count"]
  static values = { errorMessage: String }

  connect() {
    this.sortables = this.columnTargets.map((column) =>
      Sortable.create(column, {
        group: "board",
        animation: 150,
        draggable: ".board-card.movable",
        filter: "a, select, option",
        preventOnFilter: false,
        ghostClass: "board-card-ghost",
        onEnd: (event) => this.moved(event)
      })
    )
  }

  disconnect() { this.sortables?.forEach((s) => s.destroy()) }

  async moved(event) {
    const { item, from, to, oldIndex, newIndex } = event
    if (from === to && oldIndex === newIndex) return

    const body = JSON.stringify({ status_id: to.dataset.statusId, position: newIndex })
    let failure = null
    let result = {}
    try {
      const response = await fetch(item.dataset.moveUrl, {
        method: "PATCH",
        headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": this.csrfToken },
        body
      })
      result = await response.json().catch(() => ({}))
      if (!response.ok) failure = result.error || this.errorMessageValue
    } catch (_error) {
      failure = this.errorMessageValue
    }

    if (failure) {
      this.revert(item, from, oldIndex)
      this.notify(failure)
    } else {
      const select = item.querySelector("select")
      if (select) select.value = to.dataset.statusId
      // The "No QA assigned" chip only belongs in Ready for QA.
      if (to.dataset.readyForQa !== "true") item.querySelector(".qa-missing")?.remove()
      if (result.needs_qa) this.element.dispatchEvent(new CustomEvent("board:qa-needed", { bubbles: true, detail: { url: result.qa_url, key: item.querySelector(".task-key")?.textContent.trim() } }))
    }
    this.updateCounts()
  }

  revert(item, from, index) {
    const reference = from.children[index] || null
    from.insertBefore(item, reference)
  }

  updateCounts() {
    this.columnTargets.forEach((column, i) => { this.countTargets[i].textContent = column.querySelectorAll(".board-card").length })
  }

  notify(message) {
    const container = document.querySelector("[data-board-target='toasts']") || document.body
    const el = document.createElement("div")
    el.className = "alert alert-danger shadow-sm"
    el.setAttribute("role", "alert")
    el.textContent = message
    container.appendChild(el)
    setTimeout(() => el.remove(), 5000)
  }

  get csrfToken() { return document.querySelector("meta[name='csrf-token']")?.content }
}
