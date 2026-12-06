import { Controller } from "@hotwired/stimulus"

// Jira-style text editor for a <textarea>: formatting toolbar, keyboard shortcuts and a Write / Preview toggle.
// The stored text is Markdown; Preview asks the server to render it with the same safe renderer used for display.
export default class extends Controller {
  static targets = ["input", "write", "preview", "writeTab", "previewTab", "toolbar"]
  static values = { previewUrl: String }

  // ---- toolbar -------------------------------------------------------------------------------
  wrap(event) {
    event.preventDefault()
    const { before = "", after = "", placeholder = "text" } = event.currentTarget.dataset
    this.surround(before, after, placeholder)
  }

  prefix(event) {
    event.preventDefault()
    const { prefix, numbered } = event.currentTarget.dataset
    const input = this.inputTarget
    const start = input.value.lastIndexOf("\n", input.selectionStart - 1) + 1
    let end = input.value.indexOf("\n", input.selectionEnd)
    if (end === -1) end = input.value.length
    const lines = input.value.slice(start, end).split("\n")
    const text = lines.map((line, i) => `${numbered ? `${i + 1}. ` : prefix}${line}`).join("\n")
    this.replace(start, end, text, start, start + text.length)
  }

  link(event) {
    event.preventDefault()
    const input = this.inputTarget
    const selected = input.value.slice(input.selectionStart, input.selectionEnd) || "link text"
    const url = "https://"
    const text = `[${selected}](${url})`
    const start = input.selectionStart
    const urlStart = start + selected.length + 3
    this.replace(start, input.selectionEnd, text, urlStart, urlStart + url.length)
  }

  codeBlock(event) {
    event.preventDefault()
    this.surround("\n```\n", "\n```\n", "code")
  }

  mention(event) {
    event.preventDefault()
    this.surround("@", "", "")
  }

  shortcut(event) {
    if (!(event.metaKey || event.ctrlKey)) return
    const key = event.key.toLowerCase()
    if (key === "b") { event.preventDefault(); this.surround("**", "**", "bold text") }
    else if (key === "i") { event.preventDefault(); this.surround("_", "_", "italic text") }
    else if (key === "k") this.link(event)
  }

  // ---- write / preview -----------------------------------------------------------------------
  showWrite(event) {
    event?.preventDefault()
    this.writeTarget.hidden = false
    this.previewTarget.hidden = true
    this.toolbarTarget.classList.remove("disabled")
    this.setTabs(true)
    this.inputTarget.focus()
  }

  async showPreview(event) {
    event?.preventDefault()
    const text = this.inputTarget.value
    this.writeTarget.hidden = true
    this.previewTarget.hidden = false
    this.toolbarTarget.classList.add("disabled")
    this.setTabs(false)
    if (!text.trim()) { this.previewTarget.textContent = "Nothing to preview yet."; return }
    this.previewTarget.textContent = "Rendering…"
    try {
      const response = await fetch(this.previewUrlValue, {
        method: "POST",
        headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content },
        body: JSON.stringify({ text })
      })
      if (!response.ok) throw new Error("preview failed")
      const { html } = await response.json()
      this.previewTarget.innerHTML = html // sanitised on the server by MarkdownRenderer
    } catch (_error) {
      this.previewTarget.textContent = "Preview isn't available right now."
    }
  }

  // ---- helpers -------------------------------------------------------------------------------
  surround(before, after, placeholder) {
    const input = this.inputTarget
    const start = input.selectionStart
    const end = input.selectionEnd
    const selected = input.value.slice(start, end) || placeholder
    const text = `${before}${selected}${after}`
    this.replace(start, end, text, start + before.length, start + before.length + selected.length)
  }

  replace(start, end, text, selectStart, selectEnd) {
    const input = this.inputTarget
    input.focus()
    input.setRangeText(text, start, end, "end")
    input.setSelectionRange(selectStart, selectEnd)
    input.dispatchEvent(new Event("input", { bubbles: true }))
  }

  setTabs(write) {
    this.writeTabTarget.classList.toggle("active", write)
    this.previewTabTarget.classList.toggle("active", !write)
    this.writeTabTarget.setAttribute("aria-selected", write)
    this.previewTabTarget.setAttribute("aria-selected", !write)
  }
}
