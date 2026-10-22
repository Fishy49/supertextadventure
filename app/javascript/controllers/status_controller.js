import { Controller } from "@hotwired/stimulus"

// The status line. The tab title follows the room, and the health number
// flashes once when it changes, so a hit registers without a toast.
let last = { game: null, hp: null }

export default class extends Controller {
  static targets = ["hp"]
  static values = { room: String, hp: String, game: String }

  connect() {
    if (this.roomValue) {
      document.title = `${this.roomValue} - Super Text Adventure`
    }

    const changed = last.game === this.gameValue && last.hp !== null && last.hp !== this.hpValue
    if (changed && this.hasHpTarget) {
      this.hpTarget.classList.add("is-changed")
    }

    last = { game: this.gameValue, hp: this.hpValue }
  }
}
