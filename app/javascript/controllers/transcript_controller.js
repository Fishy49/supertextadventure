import { Controller } from "@hotwired/stimulus"

// Words in the transcript that stand for commands: an exit, a thing in the
// room, a combat option. Clicking one types it at the prompt and sends it,
// so the parser stays the only way into the engine.
export default class extends Controller {
  run(event) {
    const command = event.params.command
    if (!command) { return }

    const game = window.stimulus_controller("terminalInput", "game")
    if (!game) { return }

    game.send_command(command)
  }
}
