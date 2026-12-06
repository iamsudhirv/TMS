import { Controller } from "@hotwired/stimulus"

// Quick @mention chips under the comment box: clicking a chip inserts "@username " at the cursor.
export default class extends Controller {
  static targets = ["input"]

  insert(event) {
    event.preventDefault()
    const handle = `@${event.currentTarget.dataset.username} `
    const input = this.inputTarget
    const start = input.selectionStart ?? input.value.length
    const end = input.selectionEnd ?? input.value.length
    const before = input.value.slice(0, start)
    const prefix = before.length && !/\s$/.test(before) ? " " : ""
    input.value = before + prefix + handle + input.value.slice(end)
    const cursor = (before + prefix + handle).length
    input.focus()
    input.setSelectionRange(cursor, cursor)
  }

  submitOnShortcut(event) {
    if (event.key === "Enter" && (event.metaKey || event.ctrlKey)) this.element.requestSubmit()
  }
}
