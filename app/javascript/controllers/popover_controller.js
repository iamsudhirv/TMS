import { Controller } from "@hotwired/stimulus"
import { Popover } from "bootstrap"

// Hover/focus popover listing every status with its count. Content is built with DOM APIs (textContent), never HTML strings.
export default class extends Controller {
  static values = { title: String, items: Array }

  connect() {
    this.popover = new Popover(this.element, {
      trigger: "hover focus", placement: "top", container: "body", html: true, title: this.titleValue,
      customClass: "status-popover", content: () => this.content()
    })
  }

  disconnect() { this.popover?.dispose() }

  content() {
    const list = document.createElement("ul")
    list.className = "status-pop-list"
    this.itemsValue.forEach((item) => {
      const row = document.createElement("li")
      const dot = document.createElement("span")
      dot.className = `status-pop-dot seg-bg-${item.color}`
      const name = document.createElement("span")
      name.className = "status-pop-name"
      name.textContent = item.name
      const count = document.createElement("strong")
      count.textContent = item.count
      row.append(dot, name, count)
      list.append(row)
    })
    return list
  }
}
