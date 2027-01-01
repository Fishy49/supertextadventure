# frozen_string_literal: true

# Runs when a web server starts, not for bin/world, consoles or rake tasks.
Rails.application.server do
  # Skip entirely when no database is reachable.
  begin
    next unless ActiveRecord::Base.connection_pool.with_connection { |conn| conn.table_exists?("worlds") }
  rescue ActiveRecord::NoDatabaseError, ActiveRecord::ConnectionNotEstablished
    next
  end

  GameWorldSync.run
end
