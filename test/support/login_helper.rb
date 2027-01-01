# frozen_string_literal: true

module LoginHelper
  def log_in_as(user)
    post sessions_url, params: { username: user.username, password: "testpassword" }
  end

  # What the browser sends when a player presses return.
  def say(game, text, game_user_id: game.game_user(User.find(session[:user_id]))&.id)
    post create_message_url, params: { message: { game_id: game.id, game_user_id: game_user_id, content: text } },
                             headers: { "Accept" => "text/vnd.turbo-stream.html" }
  end
end
