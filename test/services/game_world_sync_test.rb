# frozen_string_literal: true

require "test_helper"
require "open3"

class GameWorldSyncTest < ActiveSupport::TestCase
  GOOD = {
    "meta" => { "name" => "Good World", "description" => "Fine.", "starting_room" => "a" },
    "rooms" => { "a" => { "name" => "A", "description" => "A.", "exits" => {} } }
  }.freeze

  test "a bad file is skipped and the good ones still load" do
    Dir.mktmpdir do |dir|
      write dir, "1_dangling_exit.json", with_name("Bad Exit", "rooms" => { "a" => { "name" => "A", "description" => "A.", "exits" => { "north" => "nowhere" } } })
      write dir, "2_items_is_text.json", with_name("Bad Items", "items" => "x")
      write dir, "3_list.json", []
      File.write(File.join(dir, "4_broken.json"), "{")
      write dir, "5_good.json", GOOD

      GameWorldSync.run(Pathname(dir))
    end

    assert_equal ["Good World"], World.where(name: ["Good World", "Bad Exit", "Bad Items"]).pluck(:name)
  end

  # Starting a console, a rake task or bin/world boots the app but not a server.
  test "bin/world does not save the files in games/ to the database" do
    database = ActiveRecord::Base.connection_db_config.database
    url = ENV["DATABASE_URL"]&.sub(%r{[^/]*\z}, database) || "postgres:///#{database}"
    World.where(name: "The Crystal Quest").delete_all

    out, status = Open3.capture2e({ "DATABASE_URL" => url }, "bin/world", "check", "games/the_crystal_quest.json",
                                  chdir: Rails.root.to_s)

    assert status.success?, out
    assert_not World.exists?(name: "The Crystal Quest")
  end

  private

    def write(dir, file, world)
      File.write(File.join(dir, file), JSON.generate(world))
    end

    def with_name(name, sections)
      GOOD.merge("meta" => GOOD["meta"].merge("name" => name), **sections)
    end
end
