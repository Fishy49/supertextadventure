# frozen_string_literal: true

module ClassicGame
  # One thing that happened in a game, as plain data. "seen_by" lists the ids
  # of the players who may know of it, or says "everyone".
  module Event
    SEEN_BY = {
      "everyone" => %w[started rolled],
      "player" => %w[text refused help saved restart_asked restart_cancelled outcome]
    }.freeze

    module_function

    def build(type, player_id:, **facts)
      player = { "id" => player_id.to_s }
      { "type" => type, "seen_by" => seen_by(type, player_id), "player" => player, **facts.stringify_keys }.compact
    end

    def seen_by(type, player_id)
      audience, = SEEN_BY.find { |_, types| types.include?(type) } || raise(ArgumentError, "unknown event #{type}")
      audience == "player" ? [player_id.to_s] : audience
    end

    def seen_by?(event, player_id)
      event["seen_by"] == "everyone" || event["seen_by"].include?(player_id.to_s)
    end
  end
end
