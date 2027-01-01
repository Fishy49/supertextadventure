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

    assert_includes @game.reload.room_state("cave")["items"], "rusty_key"
    assert_equal 3, @game.messages.where(game_user: nil).where("id > ?", lines.last.id).count
  end

  test "lines typed after a restart survive it" do
    lines = type("restart", "yes", "take rusty key")

    lines.reverse_each { |line| ClassicCommandJob.perform_now(line.id) }

    assert_equal ["rusty_key"], @game.reload.player_state(@user.id)["inventory"]
    assert Message.exists?(lines.last.id)
    assert(@game.messages.any? { |message| message.content.include?("GAME RESTARTED") })
  end

  test "a command that fails changes nothing, gets an answer and does not hold up the next line" do
    @game.game_state["world_snapshot"]["items"]["rusty_key"]["name"] = nil
    @game.game_state["world_snapshot"]["items"]["rusty_key"]["keywords"] = 7
    @game.save!
    lines = type("take rusty", "south")

    lines.each { |line| ClassicCommandJob.perform_now(line.id) }

    replies = @game.messages.where("id > ?", lines.last.id).oldest.map(&:content)
    assert_match(/Something went wrong/, replies.first)
    assert_equal "cave", @game.reload.player_state(@user.id)["current_room"]
  end

  private

    # Hold the jobs back so each test decides when they run.
    def queue_adapter_for_test
      ActiveJob::QueueAdapters::TestAdapter.new
    end

    def type(*texts)
      texts.map { |text| @game.messages.create!(game_user: @seat, content: text) }
    end
end
