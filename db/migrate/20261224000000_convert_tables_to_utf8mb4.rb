# frozen_string_literal: true

# See ADR 0010. Writes to each table are blocked while it converts.
class ConvertTablesToUtf8mb4 < ActiveRecord::Migration[8.1]
  CHARSET = "utf8mb4"
  COLLATION = "utf8mb4_0900_ai_ci"
  # Too big to rebuild until it has been trimmed (#1874)
  SKIPPED_TABLES = %w[api_statistics].freeze
  # The characters Ruby's String#strip removes, which is how Policy normalises names
  SURROUNDING_WHITESPACE = '\A[\x00\x09-\x0D ]+|[\x00\x09-\x0D ]+\z'

  def up
    # First, as table changes can't be rolled back if the name cleanup fails after them
    check_for_policy_name_collisions

    execute "ALTER DATABASE #{quote_table_name(current_database)} CHARACTER SET #{CHARSET} COLLATE #{COLLATION}"

    (tables - SKIPPED_TABLES).each do |table|
      next if table_options(table)[:collation] == COLLATION

      # Older tables are ROW_FORMAT=COMPACT, which can't index a utf8mb4 varchar(255)
      execute "ALTER TABLE #{quote_table_name(table)} ROW_FORMAT=DYNAMIC, " \
              "CONVERT TO CHARACTER SET #{CHARSET} COLLATE #{COLLATION}"
    end

    # Compared by length, as = ignores trailing spaces until the column has the new collation
    execute "UPDATE policies SET name = #{stripped_name} WHERE CHAR_LENGTH(name) != CHAR_LENGTH(#{stripped_name})"
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

  private

  def stripped_name
    "REGEXP_REPLACE(name, #{connection.quote(SURROUNDING_WHITESPACE)}, '')"
  end

  # Which policy to rename is an editorial call, so this leaves it to a person
  def check_for_policy_name_collisions
    collisions = select_values(<<~SQL.squish)
      SELECT GROUP_CONCAT(id ORDER BY id SEPARATOR ', ') FROM policies
      GROUP BY CONVERT(#{stripped_name} USING #{CHARSET}) COLLATE #{COLLATION}
      HAVING COUNT(*) > 1
    SQL
    return if collisions.empty?

    raise "Rename these policies so their names differ, then run the migration again. IDs: #{collisions.join('; ')}"
  end
end
