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
end
