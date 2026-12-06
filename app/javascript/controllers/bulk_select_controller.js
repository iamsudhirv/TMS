import { Controller } from "@hotwired/stimulus"

// Row checkboxes + a "select all" box; the action bar (bulk assign) appears while something is ticked.
export default class extends Controller {
  static targets = ["all", "row", "bar", "count"]

  connect() { this.update() }

  toggleAll() {
    this.rowTargets.forEach((row) => { row.checked = this.allTarget.checked })
    this.update()
  }

  clear() {
    this.rowTargets.forEach((row) => { row.checked = false })
    this.update()
  }

  update() {
    const total = this.rowTargets.length
    const ticked = this.rowTargets.filter((row) => row.checked).length
    if (this.hasBarTarget) this.barTarget.hidden = ticked === 0
    if (this.hasCountTarget) this.countTarget.textContent = ticked
    if (this.hasAllTarget) {
      this.allTarget.checked = total > 0 && ticked === total
      this.allTarget.indeterminate = ticked > 0 && ticked < total
    }
  }
}
