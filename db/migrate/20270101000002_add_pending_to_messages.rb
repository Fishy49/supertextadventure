# frozen_string_literal: true

# A command typed in a classic game is pending until the engine has played it.
class AddPendingToMessages < ActiveRecord::Migration[8.1]
  def change
    add_column :messages, :pending, :boolean, default: false, null: false
  end
end
