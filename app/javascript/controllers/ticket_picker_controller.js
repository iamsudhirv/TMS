import { Controller } from "@hotwired/stimulus"

// A searchable list of this project's tickets under the "Blocked by" field: focusing it shows the latest tickets, typing narrows
// them, and picking one fills the field with its key.
export default class extends Controller {
  static targets = ["input", "list"]
  static values = { url: String, delay: { type: Number, default: 200 } }

  disconnect() { clearTimeout(this.timer); this.controller?.abort() }

  search() {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.load(), this.delayValue)
  }

  async load() {
    this.controller?.abort()
    this.controller = new AbortController()
    try {
      const response = await fetch(`${this.urlValue}?q=${encodeURIComponent(this.inputTarget.value.trim())}`, { headers: { Accept: "application/json" }, signal: this.controller.signal })
      if (!response.ok) return
      this.render(await response.json())
    } catch (_error) { /* aborted by a newer search, or offline: keep what is shown */ }
  }

  render(tickets) {
    this.active = -1
    if (!tickets.length) {
      const empty = document.createElement("li")
      empty.className = "ticket-picker-empty"
      empty.textContent = "No matching tickets"
      this.listTarget.replaceChildren(empty)
    } else {
      this.listTarget.replaceChildren(...tickets.map((ticket) => this.item(ticket)))
    }
    this.listTarget.hidden = false
  }

  item(ticket) {
    const li = document.createElement("li")
    li.className = "ticket-picker-item"
    li.setAttribute("role", "option")
    li.tabIndex = -1
    const key = document.createElement("span")
    key.className = "task-key"
    key.textContent = ticket.key
    const title = document.createElement("span")
    title.className = "ticket-picker-title"
    title.textContent = ticket.title
    const status = document.createElement("small")
    status.className = "text-muted"
    status.textContent = ticket.status
    li.append(key, title, status)
    li.addEventListener("mousedown", (event) => event.preventDefault()) // keep focus in the field
    li.addEventListener("click", () => this.choose(ticket.key))
    return li
  }

  choose(key) {
    this.inputTarget.value = key
    this.listTarget.hidden = true
    this.inputTarget.focus()
  }

  keydown(event) {
    const items = Array.from(this.listTarget.querySelectorAll(".ticket-picker-item"))
    if (event.key === "Escape" && !this.listTarget.hidden) { event.stopPropagation(); this.listTarget.hidden = true; return }
    if (!items.length || this.listTarget.hidden) return
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault()
      this.active = (this.active + (event.key === "ArrowDown" ? 1 : -1) + items.length) % items.length
      items.forEach((item, i) => item.classList.toggle("active", i === this.active))
      items[this.active].scrollIntoView({ block: "nearest" })
    } else if (event.key === "Enter" && this.active >= 0) {
      event.preventDefault()
      items[this.active].click()
    }
  }
}
