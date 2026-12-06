import { Controller } from "@hotwired/stimulus"

// Searchable multi-select built over a native <select multiple> (which stays in the form, so it still works without
// JavaScript). Selected options show as removable tags; the menu filters as you type and is fully keyboard operable.
// Option hints: data-initials (avatar bubble), data-meta (small grey text), data-color (renders as a coloured chip).
export default class extends Controller {
  static values = { placeholder: { type: String, default: "Search…" }, empty: { type: String, default: "No matches" } }

  connect() {
    this.select = this.element
    this.select.hidden = true
    this.active = -1
    this.build()
    this.render()
    // composedPath() is captured at dispatch time, so it still includes an option we re-rendered during the click
    this.outside = (event) => { if (!event.composedPath().includes(this.root)) this.close() }
    document.addEventListener("click", this.outside)
  }

  disconnect() {
    document.removeEventListener("click", this.outside)
    this.root?.remove()
    if (this.select) this.select.hidden = false
  }

  // ---- DOM -----------------------------------------------------------------------------------
  build() {
    const id = `ms-${Math.random().toString(36).slice(2, 8)}`
    this.root = document.createElement("div")
    this.root.className = "ms"
    this.control = this.el("div", "ms-control")
    this.tags = this.el("span", "ms-tags")
    this.input = this.el("input", "ms-search")
    this.input.type = "text"
    this.input.autocomplete = "off"
    this.input.placeholder = this.placeholderValue
    this.input.setAttribute("role", "combobox")
    this.input.setAttribute("aria-expanded", "false")
    this.input.setAttribute("aria-controls", `${id}-list`)
    this.input.setAttribute("aria-autocomplete", "list")
    const label = document.querySelector(`label[for="${this.select.id}"]`)
    this.input.setAttribute("aria-label", label ? label.textContent.trim() : "Select")
    this.toggle = this.el("button", "ms-toggle")
    this.toggle.type = "button"
    this.toggle.tabIndex = -1
    this.toggle.setAttribute("aria-label", "Show options")
    this.toggle.textContent = "▾"
    this.menu = this.el("ul", "ms-menu")
    this.menu.id = `${id}-list`
    this.menu.setAttribute("role", "listbox")
    this.menu.setAttribute("aria-multiselectable", "true")
    this.menu.hidden = true
    this.control.append(this.tags, this.input, this.toggle)
    this.root.append(this.control, this.menu)
    this.select.after(this.root)

    this.control.addEventListener("click", (e) => { if (!e.target.closest(".ms-remove")) { this.input.focus(); this.open() } })
    this.toggle.addEventListener("click", (e) => { e.stopPropagation(); this.menu.hidden ? this.open() : this.close(); this.input.focus() })
    this.input.addEventListener("input", () => { this.open(); this.renderMenu() })
    this.input.addEventListener("keydown", (e) => this.keydown(e))
  }

  el(tag, className) { const node = document.createElement(tag); node.className = className; return node }

  get options() { return Array.from(this.select.options) }

  // ---- rendering -----------------------------------------------------------------------------
  render() { this.renderTags(); this.renderMenu() }

  renderTags() {
    const selected = this.options.filter((o) => o.selected)
    this.tags.replaceChildren(...selected.map((option) => {
      const tag = this.el("span", option.dataset.color ? `ms-tag chip chip-${option.dataset.color}` : "ms-tag")
      const text = document.createElement("span")
      text.textContent = option.text
      const remove = this.el("button", "ms-remove")
      remove.type = "button"
      remove.setAttribute("aria-label", `Remove ${option.text}`)
      remove.textContent = "×"
      remove.addEventListener("click", (e) => { e.stopPropagation(); this.toggleOption(option) })
      tag.append(text, remove)
      return tag
    }))
    this.input.placeholder = selected.length ? "" : this.placeholderValue
  }

  renderMenu() {
    const query = this.input.value.trim().toLowerCase()
    this.visible = this.options.filter((o) => o.value !== "" && (!query || o.text.toLowerCase().includes(query)))
    if (this.active >= this.visible.length) this.active = this.visible.length - 1
    if (!this.visible.length) {
      const empty = this.el("li", "ms-empty")
      empty.textContent = this.emptyValue
      this.menu.replaceChildren(empty)
      return
    }
    this.menu.replaceChildren(...this.visible.map((option, index) => {
      const item = this.el("li", "ms-option" + (option.selected ? " selected" : "") + (index === this.active ? " active" : ""))
      item.setAttribute("role", "option")
      item.setAttribute("aria-selected", option.selected)
      const box = this.el("span", "ms-check")
      box.textContent = option.selected ? "✓" : ""
      item.append(box)
      if (option.dataset.initials) { const avatar = this.el("span", "ms-avatar"); avatar.textContent = option.dataset.initials; item.append(avatar) }
      if (option.dataset.color) { const chip = this.el("span", `chip chip-${option.dataset.color}`); chip.textContent = option.text; item.append(chip) }
      else { const name = this.el("span", "ms-name"); name.textContent = option.text; item.append(name) }
      if (option.dataset.meta) { const meta = this.el("small", "ms-meta"); meta.textContent = option.dataset.meta; item.append(meta) }
      item.addEventListener("mousedown", (e) => e.preventDefault()) // keep focus in the search box
      item.addEventListener("click", () => { this.toggleOption(option); this.input.focus() })
      return item
    }))
  }

  // ---- behaviour -----------------------------------------------------------------------------
  toggleOption(option) {
    option.selected = !option.selected
    this.select.dispatchEvent(new Event("change", { bubbles: true }))
    this.render()
  }

  open() { this.menu.hidden = false; this.input.setAttribute("aria-expanded", "true"); this.renderMenu() }

  close() { this.menu.hidden = true; this.input.setAttribute("aria-expanded", "false"); this.input.value = ""; this.active = -1; this.renderMenu() }

  keydown(event) {
    if (event.key === "ArrowDown") { event.preventDefault(); this.open(); this.move(1) }
    else if (event.key === "ArrowUp") { event.preventDefault(); this.open(); this.move(-1) }
    else if (event.key === "Enter") { if (!this.menu.hidden && this.active >= 0) { event.preventDefault(); this.toggleOption(this.visible[this.active]) } }
    else if (event.key === "Escape") { this.close() }
    else if (event.key === "Backspace" && !this.input.value) {
      const selected = this.options.filter((o) => o.selected)
      if (selected.length) this.toggleOption(selected[selected.length - 1])
    } else if (event.key === "Tab") this.close()
  }

  move(step) {
    if (!this.visible.length) return
    this.active = (this.active + step + this.visible.length) % this.visible.length
    this.renderMenu()
    this.menu.querySelector(".active")?.scrollIntoView({ block: "nearest" })
  }
}
