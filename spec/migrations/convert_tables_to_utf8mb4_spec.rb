# frozen_string_literal: true

require "spec_helper"
require Rails.root.join("db/migrate/20261224000000_convert_tables_to_utf8mb4").to_s

describe ConvertTablesToUtf8mb4 do
  # ALTER TABLE commits implicitly in MySQL, so there's no transaction to roll back. Clean up by hand.
  self.use_transactional_tests = false

  let(:connection) { ActiveRecord::Base.connection }

  before do
    connection.execute(<<~SQL.squish)
      CREATE TABLE legacy_notes (id int PRIMARY KEY, title varchar(255), KEY index_legacy_notes_on_title (title))
      ENGINE=InnoDB ROW_FORMAT=COMPACT CHARACTER SET latin1
    SQL
  end

  after do
    connection.execute("DROP TABLE IF EXISTS legacy_notes")
    connection.execute("DELETE FROM policies")
  end

  # Raw SQL, as the model would strip the name before saving it
  def insert_policy(name)
    connection.execute(
      "INSERT INTO policies (name, user_id, description, private) VALUES (#{connection.quote(name)}, 1, 'Example', 0)"
    )
    connection.select_value("SELECT LAST_INSERT_ID()")
  end

  def policy_names
    connection.select_values("SELECT name FROM policies ORDER BY id")
  end

  def migrate
    ActiveRecord::Migration.suppress_messages { described_class.new.up }
  end

  def legacy_table_options
    connection.table_options("legacy_notes")
  end

  it "converts a latin1 table with an indexed varchar(255)" do
    migrate

    expect(legacy_table_options).to include(collation: "utf8mb4_0900_ai_ci")
  end

  it "strips the same whitespace from policy names as Policy does" do
    insert_policy("\tan example policy \r\n")

    migrate

    expect(policy_names).to eq ["an example policy"]
  end

  it "stops before converting anything when stripping would make two names the same" do
    ids = [insert_policy("Example policy"), insert_policy(" example policy")]

    expect { migrate }.to raise_error(StandardError, /#{ids.join(', ')}/)
    expect(legacy_table_options).to include(charset: "latin1")
  end
end
