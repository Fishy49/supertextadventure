# frozen_string_literal: true

module ClassicGame
  # One thing that happened in a game, as plain data. "seen_by" lists the ids
  # of the players who may know of it, or says "everyone".
  module Event
    # What changes a room is seen by everyone in it. What a player learns is
    # for that player alone.
    SEEN_BY = {
      "everyone" => %w[started rolled health_changed won narrated],
      "nobody" => %w[flag_set],
      "room" => %w[took dropped put opened closed used gave exit_shown left arrived npc_left npc_arrived
                   provoked engaged struck guarded hurt slain fled died
                   vanished appeared received],
      "player" => %w[refused help saved restart_asked restart_cancelled inventory looked examined
                     said nodded shrugged grunted attempted outcome already_done fight_over]
    }.freeze

    module_function

    def build(state, type, player_id: nil, room_id: nil, **facts)
      player = { "id" => player_id.to_s, "name" => state.name_of(player_id) } if player_id
      { "type" => type, "seen_by" => seen_by(state, type, player_id, room_id),
        "player" => player, **facts.stringify_keys }.compact
    end

    def seen_by(state, type, player_id, room_id)
      audience, = SEEN_BY.find { |_, types| types.include?(type) } || raise(ArgumentError, "unknown event #{type}")
      return state.players_in(room_id) if audience == "room"

      { "everyone" => "everyone", "nobody" => [], "player" => [player_id&.to_s].compact }[audience]
    end

    def seen_by?(event, player_id)
      event["seen_by"] == "everyone" || event["seen_by"].include?(player_id.to_s)
    end
  end
end
