# frozen_string_literal: true

require "test_helper"

class ClassicCommandJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @user = users(:player1)
    @game = Game.create!(name: "Job game", game_type: "classic", status: "open", max_players: 4,
                         host: @user, world: worlds(:qa_test_world))
    @seat = @game.game_user(@user)
  end

  # Three workers each grab one job, and the last typed line wins the race.
  test "lines typed quickly are played in the order they were typed" do
    lines = type("take rusty key", "south", "drop rusty key")

    lines.reverse_each { |line| ClassicCommandJob.perform_now(line.id) }

    assert_includes @game.reload.state.room_state("cave")["items"], "rusty_key"
    assert_equal 3, @game.messages.where(game_user: nil).where("id > ?", lines.last.id).count
  end

  test "lines typed after a restart survive it" do
    lines = type("restart", "yes", "take rusty key")

    lines.reverse_each { |line| ClassicCommandJob.perform_now(line.id) }

    assert_equal ["rusty_key"], @game.reload.state.player_state(@user.id)["inventory"]
    assert Message.exists?(lines.last.id)
    assert(@game.messages.any? { |message| message.content.include?("GAME RESTARTED") })
  end

  test "a command that fails changes nothing, gets an answer and does not hold up the next line" do
    @game.game_state["room_states"]["town_square"]["items"] << "health_potion"
    @game.game_state["world_snapshot"]["items"]["health_potion"]["on_use"]["amount"] = "plenty"
    @game.save!
    type("take health potion").each { |line| ClassicCommandJob.perform_now(line.id) }
    lines = type("use health potion", "south")

    lines.each { |line| ClassicCommandJob.perform_now(line.id) }

    replies = @game.messages.where("id > ?", lines.last.id).oldest.map(&:content)
    assert_match(/Something went wrong/, replies.first)
    assert_equal "cave", @game.reload.state.player_state(@user.id)["current_room"]
  end

  test "one command saves the game once" do
    line = type("take rusty key").first

    saves = count_queries(/UPDATE "games"/) { ClassicCommandJob.perform_now(line.id) }

    assert_equal 1, saves
    assert_equal ["rusty_key"], @game.reload.state.player_state(@user.id)["inventory"]
  end

  test "a restart picks up changes made to the world since the game began" do
    world = @game.world
    world.world_data["rooms"][world.starting_room]["description"] = "Freshly painted."
    world.save!

    type("look", "restart", "yes").each { |line| ClassicCommandJob.perform_now(line.id) }

    assert_includes @game.messages.latest.first.content, "Freshly painted."
  end

  private

    def count_queries(pattern, &)
      count = 0
      counter = ->(event) { count += 1 if event.payload[:sql].match?(pattern) }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &)
      count
    end

    # Hold the jobs back so each test decides when they run.
    def queue_adapter_for_test
      ActiveJob::QueueAdapters::TestAdapter.new
    end

    def type(*texts)
      texts.map { |text| @game.messages.create!(game_user: @seat, content: text) }
    end
end
