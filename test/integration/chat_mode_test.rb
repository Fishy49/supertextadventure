# frozen_string_literal: true

require "test_helper"

# A chat game: people typing at a table, with a human host who tracks health.
class ChatModeTest < ActionDispatch::IntegrationTest
  setup do
    @game = Game.create!(name: "Friday table", game_type: "chat", status: "open", max_players: 4,
                         created_by: users(:owner).id, enable_hp: true, starting_hp: 10)
    @seat = @game.game_users.create!(user: users(:player1), character_name: "Ann")
  end

  test "the host can hurt and heal a player and everyone sees it" do
    log_in_as users(:owner)
    change_health damage: 3
    assert_response :ok
    change_health heal: 2

    [users(:owner), users(:player1)].each do |user|
      log_in_as user
      get game_url(id: @game.uuid)
      assert_response :ok
      assert_match(/Ann.*took some damage.*Damaged by 3.*Ann.*was healed.*Healed by 2/m, page_text)
    end
  end

  test "the host speaks as the narrator and players as themselves" do
    log_in_as users(:owner)
    say @game, "The door creaks."
    log_in_as users(:player1)
    say @game, "I run."

    assert_equal [nil, @seat], @game.messages.oldest.map(&:game_user)
  end

  test "a roll shows up for dice of any size" do
    log_in_as users(:player1)
    ["/roll 1d20", "/roll 2d7-3", "/roll 1d100"].each { |text| say @game, text }

    get game_url(id: @game.uuid)

    assert_response :ok
    assert_equal 3, page_text.scan("Ann rolled some dice").size
    assert_match(/D7: \d D7: \d WITH MODIFIER: -3/, page_text)
  end

  test "health events saved before the fix still show" do
    @game.messages.create!(game_user_id: 0, event_type: "health_change",
                           event_data: { "previous_health" => 12, "game_user_id" => @seat.id })
    log_in_as users(:player1)

    get game_url(id: @game.uuid)

    assert_match(/Ann.*took some damage.*Damaged by 2/m, page_text)
  end

  private

    def change_health(heal: "", damage: "")
      patch game_user_url(@seat), params: { game_user: { heal: heal, damage: damage, can_message: "true" } },
                                  headers: { "Accept" => "text/vnd.turbo-stream.html" }
    end

    def page_text
      response.parsed_body.text.squish
    end
end
