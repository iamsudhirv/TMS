import { Controller } from "@hotwired/stimulus"

// Drag-and-drop file upload with a preview list. The real <input type=file> stays in the form (so it works without
// JavaScript too); this controller keeps it in sync, lets people drop or remove files, flags oversized files and
// shows a busy state while uploading. The server still validates type, size and content.
export default class extends Controller {
  static targets = ["input", "zone", "list", "submit", "summary", "current"]
  static values = { maxSize: { type: Number, default: 26214400 }, maxFiles: { type: Number, default: 10 } }

  connect() { this.files = []; this.render() }

  browse(event) {
    if (event.target.closest("button, a, label")) return
    this.inputTarget.click()
  }

  picked() { this.add(Array.from(this.inputTarget.files)) }

  dragover(event) { event.preventDefault(); this.zoneTarget.classList.add("dragging") }
  dragleave() { this.zoneTarget.classList.remove("dragging") }

  drop(event) {
    event.preventDefault()
    this.zoneTarget.classList.remove("dragging")
    this.add(Array.from(event.dataTransfer.files))
  }

  add(incoming) {
    if (this.maxFilesValue === 1) this.files = []
    if (this.maxFilesValue === 1) incoming = incoming.slice(0, 1)
    const known = new Set(this.files.map((f) => `${f.name}:${f.size}:${f.lastModified}`))
    incoming.forEach((file) => { if (!known.has(`${file.name}:${file.size}:${file.lastModified}`)) this.files.push(file) })
    this.sync()
  }

  remove(event) {
    this.files.splice(Number(event.currentTarget.dataset.index), 1)
    this.sync()
  }

  clear() { this.files = []; this.sync() }

  disconnect() { this.revoke() }

  submitting() {
    if (!this.hasSubmitTarget) return
    // Deferred so the click still submits the form.
    setTimeout(() => {
      this.submitTarget.disabled = true
      this.submitTarget.textContent = "Uploading…"
      this.zoneTarget.classList.add("busy")
    }, 0)
  }

  // --- internals -----------------------------------------------------------------------------
  sync() {
    const transfer = new DataTransfer()
    this.files.forEach((f) => transfer.items.add(f))
    this.inputTarget.files = transfer.files
    this.render()
  }

  get tooBig() { return this.files.filter((f) => f.size > this.maxSizeValue) }

  revoke() { (this.urls || []).forEach((url) => URL.revokeObjectURL(url)); this.urls = [] }

  render() {
    this.revoke()
    this.listTarget.replaceChildren(...this.files.map((file, index) => this.row(file, index)))
    const count = this.files.length
    const blocked = this.tooBig.length > 0 || count > this.maxFilesValue
    if (this.hasCurrentTarget) this.currentTarget.hidden = count > 0
    if (this.hasSubmitTarget) this.submitTarget.disabled = count === 0 || blocked
    const total = this.files.reduce((sum, f) => sum + f.size, 0)
    if (this.hasSummaryTarget) this.summaryTarget.textContent = count === 0 ? "" :
      blocked ? (count > this.maxFilesValue ? `Too many files — choose at most ${this.maxFilesValue}.` : "Remove the files marked in red (over the size limit).") :
      `${count} file${count === 1 ? "" : "s"} · ${this.size(total)}`
    if (this.hasSummaryTarget) this.summaryTarget.classList.toggle("text-danger", blocked)
    if (this.hasSubmitTarget) this.submitTarget.textContent = count > 1 ? `Upload ${count} files` : "Upload"
  }

  row(file, index) {
    const li = document.createElement("li")
    li.className = "dz-file" + (file.size > this.maxSizeValue ? " dz-error" : "")
    let badge
    if (file.type.startsWith("image/")) {
      badge = document.createElement("img")
      badge.className = "dz-thumb"
      badge.alt = ""
      badge.width = 44
      badge.height = 44
      const url = URL.createObjectURL(file)
      this.urls.push(url)
      badge.src = url
    } else {
      badge = document.createElement("span")
      badge.className = "dz-badge"
      badge.textContent = (file.name.split(".").pop() || "file").slice(0, 4).toUpperCase()
    }
    const name = document.createElement("span")
    name.className = "dz-name"
    name.textContent = file.name
    name.title = file.name
    const size = document.createElement("small")
    size.className = "dz-size"
    size.textContent = file.size > this.maxSizeValue ? `${this.size(file.size)} · too large` : this.size(file.size)
    const button = document.createElement("button")
    button.type = "button"
    button.className = "dz-remove"
    button.dataset.index = index
    button.dataset.action = "dropzone#remove"
    button.setAttribute("aria-label", `Remove ${file.name}`)
    button.textContent = "×"
    li.append(badge, name, size, button)
    return li
  }

  size(bytes) {
    if (bytes < 1024) return `${bytes} B`
    if (bytes < 1048576) return `${(bytes / 1024).toFixed(0)} KB`
    return `${(bytes / 1048576).toFixed(1)} MB`
  }
}
