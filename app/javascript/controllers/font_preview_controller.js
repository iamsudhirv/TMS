import { Controller } from "@hotwired/stimulus"

// "Add a Google font": search Google's catalog as you type (autocomplete), pick a result and preview it live.
// The preview only loads for a real font (an exact match or a picked result), so half-typed names never hit Google.
// The server still verifies the font before saving.
export default class extends Controller {
  static targets = ["input", "sample", "status", "results"]
  static values = { searchUrl: String }

  connect() { this.active = -1; this.items = [] }

  disconnect() { clearTimeout(this.timer); this.controller?.abort(); this.link?.remove() }

  // typing: debounce, then search
  search() {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.runSearch(), 200)
  }

  // clicking a "popular fonts" chip
  suggest(event) {
    this.inputTarget.value = event.currentTarget.dataset.name
    this.choose(event.currentTarget.dataset.name)
  }

  async runSearch() {
    const query = this.inputTarget.value.trim().replace(/\s+/g, " ")
    this.controller?.abort()
    if (query.length < 2) { this.closeResults(); this.reset(query ? "Keep typing to search Google Fonts…" : "Start typing to search Google Fonts."); return }
    if (!/^[A-Za-z0-9][A-Za-z0-9 ]*$/.test(query)) { this.closeResults(); this.reset("Use letters, numbers and spaces only."); return }

    this.controller = new AbortController()
    this.setStatus("Searching Google Fonts…")
    try {
      const response = await fetch(`${this.searchUrlValue}?q=${encodeURIComponent(query)}`, { headers: { Accept: "application/json" }, signal: this.controller.signal })
      if (!response.ok) throw new Error("search failed")
      const { results, error } = await response.json()
      if (error) { this.closeResults(); this.setStatus(error, "bad"); return }
      this.items = results
      this.renderResults()
      const exact = results.find((font) => font.name.toLowerCase() === query.toLowerCase())
      if (exact) this.loadPreview(exact.name)
      else if (results.length) { this.resetSample(); this.setStatus("Pick a font from the list to preview it.") }
      else { this.resetSample(); this.setStatus(`No Google font matches “${query}”.`, "bad") }
    } catch (error) {
      if (error.name !== "AbortError") { this.closeResults(); this.setStatus("Couldn't search right now. You can still type the exact font name and add it.", "bad") }
    }
  }

  keydown(event) {
    if (this.resultsTarget.hidden || !this.items.length) return
    if (event.key === "ArrowDown") { event.preventDefault(); this.move(1) }
    else if (event.key === "ArrowUp") { event.preventDefault(); this.move(-1) }
    else if (event.key === "Enter" && this.active >= 0) { event.preventDefault(); this.choose(this.items[this.active].name) }
    else if (event.key === "Escape") this.closeResults()
  }

  blur() { setTimeout(() => this.closeResults(), 150) } // let a click on a result register first

  // ---- helpers -------------------------------------------------------------------------------
  choose(name) {
    this.inputTarget.value = name
    this.closeResults()
    this.loadPreview(name)
  }

  move(step) {
    this.active = (this.active + step + this.items.length) % this.items.length
    this.renderResults()
    this.resultsTarget.querySelector(".active")?.scrollIntoView({ block: "nearest" })
  }

  renderResults() {
    this.resultsTarget.replaceChildren(...this.items.map((font, index) => {
      const item = document.createElement("li")
      item.className = "font-result" + (index === this.active ? " active" : "")
      item.setAttribute("role", "option")
      const name = document.createElement("span")
      name.className = "font-result-name"
      name.textContent = font.name
      const category = document.createElement("small")
      category.textContent = font.added ? "already added" : font.category
      item.append(name, category)
      item.addEventListener("mousedown", (event) => event.preventDefault())
      item.addEventListener("click", () => this.choose(font.name))
      return item
    }))
    this.resultsTarget.hidden = this.items.length === 0
  }

  closeResults() { this.resultsTarget.hidden = true; this.active = -1 }

  loadPreview(name) {
    this.link?.remove()
    this.setStatus("Loading the font from Google…")
    this.sampleTarget.style.fontFamily = `"${name}", sans-serif` // switch right away; the browser swaps the real font in as it arrives
    const link = document.createElement("link")
    link.rel = "stylesheet"
    link.href = `https://fonts.googleapis.com/css2?family=${name.replaceAll(" ", "+")}&display=swap`
    link.onload = () => this.setStatus("✓ This is how it looks. Click “Check & add font” to add it.", "ok")
    link.onerror = () => { this.resetSample(); this.setStatus("Google couldn't serve that font. Check the spelling.", "bad") }
    document.head.append(link)
    this.link = link
  }

  reset(message) { this.link?.remove(); this.resetSample(); this.setStatus(message) }

  resetSample() { this.sampleTarget.style.fontFamily = "" }

  setStatus(text, tone = "") {
    this.statusTarget.textContent = text
    this.statusTarget.className = `font-preview-status small ${tone === "ok" ? "text-success" : tone === "bad" ? "text-danger" : "text-muted"}`
  }
}
