# frozen_string_literal: true

class EventMessageComponent < ViewComponent::Base
  def initialize(message)
    super()

    @message = message
  end

  private

    def player
      GameUser.find_by(id: @message.event_data["game_user_id"])
    end

    # Events saved before current_health was recorded fall back to the player's health now.
    def health_change
      data = @message.event_data
      (data["current_health"] || player&.current_health).to_i - data["previous_health"].to_i
    end
end
