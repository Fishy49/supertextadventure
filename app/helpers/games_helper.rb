# frozen_string_literal: true

# Words for games and tables: who is playing, where they are, how long ago.
module GamesHelper
  def seats_label(game)
    "#{game.seated_count} of #{game.max_players} seated"
  end

  # "Solo", "With friends, 3 of 4 seated", "Hosting, 4 of 6 seated", "Seated as Pip, 4 of 6 seated"
  def game_mode_label(game, user)
    if game.solo?
      "Solo"
    elsif game.classic?
      "With friends, #{seats_label(game)}"
    elsif game.host?(user)
      "Hosting, #{seats_label(game)}"
    else
      "Seated as #{game.game_user(user)&.character_name}, #{seats_label(game)}"
    end
  end

  # The room the player is standing in, for classic games.
  def game_where(game, user)
    return nil unless game.classic?

    seat = game.game_user(user)
    return nil unless seat

    room_id = game.player_state(seat.user_id)["current_room"]
    game.world_snapshot.dig("rooms", room_id.to_s, "name")
  end

  # The status line: where you are on the left, the numbers on the right.
  # Classic games show your room, the turn, and your health; tables show
  # the table and its seats.
  def play_status(game, user)
    return { room: game.name, seats: seats_label(game) } unless game.classic?

    state = game.player_state(user.id)
    {
      room: game_where(game, user) || game.world&.name || game.name,
      turn: game.turn_count,
      hp: (state["health"] if game.enable_hp?),
      max_hp: state["max_health"]
    }
  end

  def last_played_label(game)
    "#{time_ago_in_words(game.updated_at)} ago"
  end

  # "In the Crystal Cave after 14 turns. Played 2 hours ago."
  def game_progress(game, user)
    parts = []
    if game.classic?
      where = game_where(game, user)
      turns = pluralize(game.turn_count, "turn")
      parts << (where ? "In #{where} after #{turns}" : "#{turns} taken")
    end
    parts << "Played #{last_played_label(game)}"
    "#{parts.join('. ')}."
  end

  # One line under a game's name on the home page: the mode, then the progress.
  def game_summary(game, user)
    "#{game_mode_label(game, user)}. #{game_progress(game, user)}"
  end

  def join_policy_label(game)
    if game.listed?
      game.chat? ? "listed in the tavern" : "listed on the world page"
    else
      "invite link only"
    end
  end
end
