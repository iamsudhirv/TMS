import { Controller } from "@hotwired/stimulus"

// Live preview for the text size / weight selects: the sample box follows the selection before anything is saved.
export default class extends Controller {
  static targets = ["size", "weight", "sample"]

  update() {
    this.sampleTarget.dataset.size = this.sizeTarget.value
    this.sampleTarget.dataset.weight = this.weightTarget.value
  }
}
