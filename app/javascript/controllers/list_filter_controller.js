import { Controller } from "@hotwired/stimulus"

// Filters a list by typing (matches the data-name of each item) and shows an empty message when nothing matches.
export default class extends Controller {
  static targets = ["input", "item", "empty"]

  filter() {
    const query = this.inputTarget.value.trim().toLowerCase()
    let visible = 0
    this.itemTargets.forEach((item) => {
      const match = !query || item.dataset.name.toLowerCase().includes(query)
      item.hidden = !match
      if (match) visible += 1
    })
    if (this.hasEmptyTarget) this.emptyTarget.hidden = visible > 0
  }
}
