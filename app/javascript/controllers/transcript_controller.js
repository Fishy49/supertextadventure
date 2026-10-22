import { Controller } from "@hotwired/stimulus"

// The transcript. Words that stand for commands (an exit, a thing in the
// room, a combat option) type themselves at the prompt when clicked, so the
// parser stays the only way into the engine. Coming back to a game marks
// what arrived while you were away, judged by the last message this
// browser saw.
export default class extends Controller {
  static values = { gameId: String }

  connect() {
    this.markAway()

    this.observer = new MutationObserver(() => this.remember())
    this.observer.observe(this.element, { childList: true, subtree: true })
  }

  disconnect() {
    this.observer.disconnect()
  }

  run(event) {
    const command = event.params.command
    if (!command) { return }

    const game = window.stimulus_controller("terminalInput", "game")
    if (!game) { return }

    game.send_command(command)
  }

  jump() {
    const container = document.querySelector(".grid-in-message-container")
    if (container) { container.scrollTo(0, container.scrollHeight) }
  }

  // Message ids climb with time, so the first one above the last seen id
  // is where "away" began.
  markAway() {
    const seen = this.lastSeen()
    if (seen === null) { return this.remember() }

    const first = this.messages().find((message) => this.idOf(message) > seen)
    if (first && !this.element.querySelector(".t-away")) {
      const divider = document.createElement("div")
      divider.className = "t-away"
      divider.textContent = "Since you were away"
      first.before(divider)
    }

    this.remember()
  }

  remember() {
    const ids = this.messages().map((message) => this.idOf(message))
    if (ids.length === 0) { return }

    const newest = Math.max(...ids)
    const seen = this.lastSeen()
    if (seen === null || newest > seen) { this.store(newest) }
  }

  messages() {
    return Array.from(this.element.querySelectorAll(".game-message[id^='message_']"))
  }

  idOf(message) {
    return parseInt(message.id.replace("message_", ""), 10)
  }

  get key() {
    return `sta.seen.${this.gameIdValue}`
  }

  lastSeen() {
    try {
      const value = localStorage.getItem(this.key)
      return value === null ? null : parseInt(value, 10)
    } catch {
      return null
    }
  }

  store(id) {
    try { localStorage.setItem(this.key, String(id)) } catch { /* private mode: no memory, no divider */ }
  }
}
