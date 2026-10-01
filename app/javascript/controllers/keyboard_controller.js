import { Controller } from "@hotwired/stimulus"
import { application } from "controllers/application"

// Keyboard mode. Lives on <body>. The first Tab press turns it on for the
// session: key caps appear next to anything with a hotkey and lists show
// their row numbers. The keys themselves work all the time, except while a
// field has focus.
//
// Lists opt in with data-keynav-list; rows with data-keynav-item. The row's
// primary action is the element marked data-keynav-primary, else its first
// link or button.

const STORAGE_KEY = "sta.keyboard"
const EDITABLE = "input, textarea, select, [contenteditable='true'], [contenteditable='']"
const FOCUSABLE = "a, button, input, select, textarea, [tabindex]"

export default class extends Controller {
  connect() {
    if (this.remembered()) this.enable()
    this.renumber()
    this.onRender = () => this.renumber()
    document.addEventListener("turbo:load", this.onRender)
    document.addEventListener("turbo:frame-load", this.onRender)
    document.addEventListener("turbo:render", this.onRender)
  }

  disconnect() {
    document.removeEventListener("turbo:load", this.onRender)
    document.removeEventListener("turbo:frame-load", this.onRender)
    document.removeEventListener("turbo:render", this.onRender)
  }

  keydown(event) {
    if (event.key === "Tab") { this.enable(); return }
    if (event.metaKey || event.ctrlKey || event.altKey) return

    const overlay = this.overlay
    if (overlay && overlay.open) {
      if (event.key === "Escape" || event.key === "?") { event.preventDefault(); overlay.close() }
      return
    }

    if (this.inField(event.target)) {
      if (event.key === "Escape") event.target.blur()
      return
    }

    switch (event.key) {
      case "?": event.preventDefault(); this.openOverlay(); break
      case "/": event.preventDefault(); this.focusPrompt(); break
      case "Escape": if (document.activeElement) document.activeElement.blur(); break
      case "j": case "ArrowDown": if (this.move(1)) event.preventDefault(); break
      case "k": case "ArrowUp": if (this.move(-1)) event.preventDefault(); break
      case "Enter": if (this.activate(event.target)) event.preventDefault(); break
      case "[": this.switchTab(-1); break
      case "]": this.switchTab(1); break
      default:
        if (/^[1-9]$/.test(event.key)) {
          if (this.jump(Number(event.key))) event.preventDefault()
        } else if (/^[a-z]$/.test(event.key)) {
          this.hotkey(event.key, event)
        }
    }
  }

  openOverlay() {
    const overlay = this.overlay
    if (overlay && !overlay.open) overlay.showModal()
  }

  closeOverlay() {
    const overlay = this.overlay
    if (overlay && overlay.open) overlay.close()
  }

  // --- keyboard mode ---

  enable() {
    document.documentElement.dataset.keyboard = "on"
    try { sessionStorage.setItem(STORAGE_KEY, "on") } catch { /* storage may be blocked */ }
  }

  remembered() {
    try { return sessionStorage.getItem(STORAGE_KEY) === "on" } catch { return false }
  }

  // Rows get a tabindex so the bar can land on them, and a number for the digit keys.
  renumber() {
    this.items(false).forEach((item, index) => {
      if (!item.matches(FOCUSABLE)) item.setAttribute("tabindex", "0")
      if (index < 9) {
        item.dataset.keynavIndex = String(index + 1)
      } else {
        delete item.dataset.keynavIndex
      }
    })
  }

  // --- the bar ---

  items(visibleOnly = true) {
    const all = Array.from(document.querySelectorAll("[data-keynav-item]"))
    return visibleOnly ? all.filter((item) => item.offsetParent !== null) : all
  }

  currentIndex(items) {
    const active = document.activeElement
    return items.findIndex((item) => item === active || item.contains(active))
  }

  move(delta) {
    const items = this.items()
    if (items.length === 0) return false
    const current = this.currentIndex(items)
    let next
    if (current < 0) {
      next = delta > 0 ? 0 : items.length - 1
    } else {
      next = Math.min(items.length - 1, Math.max(0, current + delta))
    }
    this.land(items[next])
    return true
  }

  jump(number) {
    const items = this.items()
    const item = items[number - 1]
    if (!item) return false
    this.land(item)
    return true
  }

  land(item) {
    item.focus({ preventScroll: true })
    item.scrollIntoView({ block: "nearest" })
  }

  activate(target) {
    const item = target.closest ? target.closest("[data-keynav-item]") : null
    if (!item || target !== item) return false
    const primary = item.querySelector("[data-keynav-primary]") || item.querySelector("a[href], button")
    if (!primary) return false
    primary.click()
    return true
  }

  // --- single keys ---

  hotkey(key, event) {
    const target = document.querySelector(`[data-hotkey="${key}"]`)
    if (!target) return
    event.preventDefault()
    target.click()
  }

  focusPrompt() {
    const prompt = document.querySelector(".terminal-input")
      || document.querySelector("input:not([type='hidden']):not([type='submit']), textarea, [contenteditable='true']")
    if (!prompt) return
    prompt.focus()
    if (prompt.isContentEditable && window.placeCaretAtEnd) window.placeCaretAtEnd(prompt)
  }

  switchTab(direction) {
    const element = document.querySelector("[data-controller~='sidebar-tabs']")
    if (!element) return
    const tabs = application.getControllerForElementAndIdentifier(element, "sidebar-tabs")
    if (tabs) tabs.step(direction)
  }

  // --- helpers ---

  inField(element) {
    return Boolean(element && element.closest && element.closest(EDITABLE))
  }

  get overlay() {
    return document.getElementById("keys-overlay")
  }
}
