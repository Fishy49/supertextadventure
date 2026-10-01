# frozen_string_literal: true

# Two front doors: worlds (classic games, run by the engine) and the tavern
# (tables, run by a host). Games stop needing globally unique names, learn a
# join policy, and worlds get an author and a listed flag.
class GameModesFlow < ActiveRecord::Migration[8.1]
  def up
    change_table :games, bulk: true do |t|
      t.remove_index :name
      t.index :created_by
      t.remove :is_friends_only
      t.string :join_policy, null: false, default: "invite_only"
      t.change_default :max_players, from: nil, to: 4
    end
    execute "UPDATE games SET max_players = 4 WHERE max_players IS NULL"

    change_table :worlds, bulk: true do |t|
      t.references :author, foreign_key: { to_table: :users }, null: true
      t.boolean :listed, null: false, default: true
      t.index :name, unique: true unless index_exists?(:worlds, :name)
    end
  end

  def down
    change_table :worlds, bulk: true do |t|
      t.remove_index :name
      t.remove :listed
      t.remove_references :author, foreign_key: { to_table: :users }
    end

    change_table :games, bulk: true do |t|
      t.change_default :max_players, from: 4, to: nil
      t.remove :join_policy
      t.boolean :is_friends_only
      t.remove_index :created_by
      t.index :name, unique: true
    end
  end
end
