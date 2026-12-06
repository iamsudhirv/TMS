import { Controller } from "@hotwired/stimulus"

// Ticks a running timer's elapsed time (h:mm) once a second; the server holds the real start time.
export default class extends Controller {
  static targets = ["display"]
  static values = { started: String }

  connect() {
    this.render()
    this.interval = setInterval(() => this.render(), 1000)
  }

  disconnect() { clearInterval(this.interval) }

  render() {
    const seconds = Math.max(0, Math.floor((Date.now() - new Date(this.startedValue).getTime()) / 1000))
    const h = Math.floor(seconds / 3600)
    const m = String(Math.floor((seconds % 3600) / 60)).padStart(2, "0")
    const s = String(seconds % 60).padStart(2, "0")
    this.displayTarget.textContent = `${h}:${m}:${s}`
  }
}
