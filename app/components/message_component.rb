# frozen_string_literal: true

class MessageComponent < ViewComponent::Base
  def initialize(message:, current_user:)
    super

    @message = message
    @user = current_user
  end

  # The world narrates in the page's foreground; what a player typed is in
  # the phosphor, like the prompt it was typed at.
  def container_classes
    classes(
      "game-message": true,
      "player-message": @message.player_message?,
      "host-message": @message.host_message? && !@message.event?
    )
  end

  def blocks
    TranscriptBlocks.parse(@message.content)
  end

  # A word that is also a command. Clicking it types the command at the
  # prompt, so the parser stays the only way into the engine.
  def command_link(label, command, css)
    return label if command.blank?

    tag.button(label, type: "button", class: ["t-link", css],
                      data: { action: "click->transcript#run", transcript_command_param: command })
  end

  # Narration keeps its line breaks. Combat lines get their numbers lit.
  def narration_html(text, numbers: false)
    lines = text.split("\n").map { |line| numbers ? light_numbers(line) : line }
    safe_join(lines, tag.br)
  end

  def light_numbers(line)
    parts = line.split(/(\d+)/).map do |part|
      part.match?(/\A\d+\z/) ? tag.span(part, class: "t-number") : part
    end
    safe_join(parts)
  end
end
