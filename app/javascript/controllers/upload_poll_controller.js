import { Controller } from "@hotwired/stimulus"

// Re-fetches the uploads frame while files are still being processed by Sidekiq; once they finish, refreshes the page so the new attachments show.
let wasActive = false

export default class extends Controller {
  static values = { active: Boolean }

  connect() {
    if (this.activeValue) {
      wasActive = true
      const frame = this.element.closest("turbo-frame")
      this.timer = setTimeout(() => frame ? frame.reload() : window.Turbo.visit(window.location.href, { action: "replace" }), 2500)
    } else if (wasActive) {
      wasActive = false
      window.Turbo.visit(window.location.href, { action: "replace" })
    }
  }

  disconnect() {
    clearTimeout(this.timer)
  }
}
