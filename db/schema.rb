# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_14_100000) do
  create_table "ai_division_summaries", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "division_id", null: false
    t.string "model", null: false
    t.text "title"
    t.text "description", size: :medium
    t.text "raw_response"
    t.text "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "system_prompt", size: :medium
    t.text "user_prompt", size: :medium
    t.integer "ingest_id"
    t.index ["division_id", "model"], name: "index_ai_division_summaries_on_division_id_and_model", unique: true
    t.index ["division_id"], name: "index_ai_division_summaries_on_division_id"
    t.index ["ingest_id"], name: "index_ai_division_summaries_on_ingest_id"
  end

  create_table "ai_policy_suggestions", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "division_id", null: false
    t.integer "policy_id"
    t.string "model", null: false
    t.string "match"
    t.string "direction"
    t.string "proposed_policy_name"
    t.text "proposed_policy_description"
    t.text "reasoning"
    t.text "raw_response"
    t.text "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["division_id", "model"], name: "index_ai_policy_suggestions_on_division_id_and_model", unique: true
    t.index ["division_id"], name: "index_ai_policy_suggestions_on_division_id"
    t.index ["policy_id"], name: "index_ai_policy_suggestions_on_policy_id"
  end

  create_table "announcements", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.text "body", null: false
    t.datetime "starts_at"
    t.datetime "ends_at"
    t.boolean "published", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "api_statistics", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "ip_address"
    t.text "query"
    t.text "user_agent"
    t.integer "user_id"
    t.datetime "created_at"
    t.datetime "updated_at"
    t.index ["created_at"], name: "index_api_statistics_on_created_at"
  end

  create_table "bills", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "official_id"
    t.text "url"
    t.datetime "created_at"
    t.datetime "updated_at"
    t.text "title"
  end

  create_table "bills_divisions", id: false, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "division_id", null: false
    t.integer "bill_id", null: false
  end

  create_table "daily_api_usages", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "user_id", null: false
    t.date "date", null: false
    t.integer "count", default: 0, null: false
    t.index ["date"], name: "index_daily_api_usages_on_date"
    t.index ["user_id", "date"], name: "index_daily_api_usages_on_user_id_and_date", unique: true
  end

  create_table "delayed_jobs", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "priority", default: 0, null: false
    t.integer "attempts", default: 0, null: false
    t.text "handler", null: false
    t.text "last_error"
    t.datetime "run_at"
    t.datetime "locked_at"
    t.datetime "failed_at"
    t.string "locked_by"
    t.string "queue"
    t.datetime "created_at"
    t.datetime "updated_at"
    t.index ["priority", "run_at"], name: "delayed_jobs_priority"
  end

  create_table "division_infos", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "division_id", null: false
    t.integer "rebellions", null: false
    t.integer "tells", null: false
    t.integer "turnout", null: false
    t.integer "possible_turnout", null: false
    t.integer "aye_majority", null: false
    t.datetime "created_at"
    t.datetime "updated_at"
    t.index ["division_id"], name: "division_id"
  end

  create_table "divisions", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.date "date", null: false
    t.integer "number", null: false
    t.string "house", null: false
    t.text "name", null: false
    t.text "source_url", null: false
    t.text "debate_url", null: false
    t.text "motion", null: false
    t.string "clock_time"
    t.text "debate_gid", null: false
    t.datetime "created_at"
    t.datetime "updated_at"
    t.boolean "proof"
    t.index ["date", "number", "house"], name: "division_date_2", unique: true
    t.index ["date"], name: "division_date"
    t.index ["house"], name: "house"
    t.index ["id", "date", "clock_time"], name: "index_divisions_on_id_and_date_and_clock_time"
    t.index ["number"], name: "division_number"
  end

  create_table "electorates", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "name", limit: 100, null: false
    t.boolean "main_name", null: false
    t.date "from_date", default: "1000-01-01", null: false
    t.date "to_date", default: "9999-12-31", null: false
    t.string "house", default: "commons", null: false
    t.datetime "created_at"
    t.datetime "updated_at"
    t.index ["from_date"], name: "from_date"
    t.index ["id", "name"], name: "cons_id"
    t.index ["name"], name: "name"
    t.index ["to_date"], name: "to_date"
  end

  create_table "email_suppressions", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "address", null: false
    t.string "reason", null: false
    t.string "postal_event"
    t.string "reply_excerpt"
    t.datetime "suppressed_at", null: false
    t.datetime "lifted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.virtual "active_address", type: :string, as: "if((`lifted_at` is null),`address`,NULL)"
    t.index ["active_address"], name: "index_email_suppressions_on_active_address", unique: true
    t.index ["address", "lifted_at"], name: "index_email_suppressions_on_address_and_lifted_at"
  end

  create_table "flipper_features", charset: "utf8mb3", collation: "utf8mb3_unicode_ci", force: :cascade do |t|
    t.string "key", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_flipper_features_on_key", unique: true
  end

  create_table "flipper_gates", charset: "utf8mb3", collation: "utf8mb3_unicode_ci", force: :cascade do |t|
    t.string "feature_key", null: false
    t.string "key", null: false
    t.string "value"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["feature_key", "key", "value"], name: "index_flipper_gates_on_feature_key_and_key_and_value", unique: true
  end

  create_table "ingests", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "kind", null: false
    t.string "status", default: "queued", null: false
    t.integer "user_id"
    t.string "original_filename"
    t.string "file_path"
    t.integer "records_saved", default: 0, null: false
    t.text "error"
    t.datetime "processed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["kind", "status"], name: "index_ingests_on_kind_and_status"
    t.index ["user_id"], name: "index_ingests_on_user_id"
  end

  create_table "member_infos", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "member_id", null: false
    t.integer "rebellions", null: false
    t.integer "tells", null: false
    t.integer "votes_attended", null: false
    t.integer "votes_possible", null: false
    t.integer "aye_majority", null: false
    t.datetime "created_at"
    t.datetime "updated_at"
    t.index ["member_id"], name: "mp_id"
  end

  create_table "members", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "gid", limit: 100, null: false
    t.text "source_gid", null: false
    t.string "first_name", limit: 100, null: false
    t.string "last_name", limit: 100, null: false
    t.string "title", limit: 50, null: false
    t.string "constituency", limit: 100, null: false
    t.string "party", limit: 100, null: false
    t.string "house", null: false
    t.date "entered_house", default: "1000-01-01", null: false
    t.date "left_house", default: "9999-12-31", null: false
    t.string "entered_reason", limit: 16, default: "unknown", null: false
    t.string "left_reason", limit: 28, default: "unknown", null: false
    t.integer "person_id"
    t.datetime "created_at"
    t.datetime "updated_at"
    t.index ["entered_house"], name: "entered_house"
    t.index ["gid"], name: "gid"
    t.index ["house"], name: "house"
    t.index ["left_house"], name: "left_house"
    t.index ["party"], name: "party"
    t.index ["person_id"], name: "person"
    t.index ["title", "first_name", "last_name", "constituency", "entered_house", "left_house", "house"], name: "title", unique: true
  end

  create_table "offices", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "dept", null: false
    t.string "position", null: false
    t.string "responsibility", null: false
    t.date "from_date", default: "1000-01-01", null: false
    t.date "to_date", default: "9999-12-31", null: false
    t.integer "person_id"
    t.datetime "created_at"
    t.datetime "updated_at"
    t.index ["person_id"], name: "person"
  end

  create_table "people", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at"
    t.datetime "updated_at"
    t.text "small_image_url"
    t.text "large_image_url"
    t.text "extra_large_image_url"
  end

  create_table "people_distances", charset: "utf8mb3", collation: "utf8mb3_unicode_ci", force: :cascade do |t|
    t.integer "person1_id", null: false
    t.integer "person2_id", null: false
    t.integer "nvotessame", null: false
    t.integer "nvotesdiffer", null: false
    t.float "distance_b", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["person1_id", "person2_id"], name: "index_people_distances_on_person1_id_and_person2_id", unique: true
    t.index ["person1_id"], name: "index_people_distances_on_person1_id"
    t.index ["person2_id"], name: "index_people_distances_on_person2_id"
  end

  create_table "policies", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "name", limit: 100, null: false
    t.integer "user_id", null: false
    t.text "description", null: false
    t.integer "private", limit: 1, null: false
    t.datetime "created_at"
    t.datetime "updated_at"
    t.index ["id", "name", "user_id"], name: "dream_id", unique: true
    t.index ["name"], name: "index_policies_on_name", unique: true
    t.index ["user_id"], name: "user_id"
  end

  create_table "policy_divisions", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "policy_id", null: false
    t.string "vote", limit: 10, null: false
    t.integer "division_id"
    t.datetime "created_at"
    t.datetime "updated_at"
    t.index ["division_id", "policy_id"], name: "index_policy_divisions_on_division_id_and_policy_id", unique: true
    t.index ["division_id"], name: "index_policy_divisions_on_division_id"
    t.index ["policy_id"], name: "dream_id"
  end

  create_table "policy_person_distances", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "policy_id", null: false
    t.integer "person_id", null: false
    t.integer "nvotessame"
    t.integer "nvotessamestrong"
    t.integer "nvotesdiffer"
    t.integer "nvotesdifferstrong"
    t.integer "nvotesabsent"
    t.integer "nvotesabsentstrong"
    t.float "distance_a"
    t.float "distance_b"
    t.datetime "created_at"
    t.datetime "updated_at"
    t.index ["person_id"], name: "person"
    t.index ["policy_id", "person_id"], name: "dream_id_2", unique: true
    t.index ["policy_id"], name: "dream_id"
  end

  create_table "users", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "name", null: false
    t.string "email"
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "remember_created_at"
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "current_sign_in_at"
    t.datetime "last_sign_in_at"
    t.string "current_sign_in_ip"
    t.string "last_sign_in_ip"
    t.string "confirmation_token"
    t.datetime "confirmed_at"
    t.datetime "confirmation_sent_at"
    t.string "unconfirmed_email"
    t.datetime "created_at"
    t.datetime "updated_at"
    t.string "api_key"
    t.boolean "admin", default: false, null: false
    t.boolean "staff", default: false, null: false
    t.datetime "disposable_email_detected_at"
    t.index ["api_key"], name: "index_users_on_api_key", unique: true
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
  end

  create_table "versions", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "item_type", null: false
    t.integer "item_id", null: false
    t.string "event", null: false
    t.string "whodunnit"
    t.text "object"
    t.datetime "created_at"
    t.integer "policy_id"
    t.text "object_changes"
    t.integer "division_id"
    t.index ["division_id"], name: "index_versions_on_division_id"
    t.index ["item_type", "item_id"], name: "index_versions_on_item_type_and_item_id"
    t.index ["policy_id"], name: "index_versions_on_policy_id"
  end

  create_table "votes", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "division_id", null: false
    t.integer "member_id", null: false
    t.string "vote", limit: 10
    t.boolean "teller", default: false, null: false
    t.datetime "created_at"
    t.datetime "updated_at"
    t.index ["division_id", "member_id"], name: "division_id_2", unique: true
    t.index ["division_id"], name: "division_id"
    t.index ["member_id"], name: "mp_id"
    t.index ["teller"], name: "index_votes_on_teller"
    t.index ["vote"], name: "index_votes_on_vote"
  end

  create_table "watches", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "watchable_id"
    t.string "watchable_type"
    t.integer "user_id"
  end

  create_table "whips", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "division_id", null: false
    t.string "party", limit: 200, null: false
    t.integer "aye_votes", null: false
    t.integer "aye_tells", null: false
    t.integer "no_votes", null: false
    t.integer "no_tells", null: false
    t.integer "both_votes", null: false
    t.integer "abstention_votes", null: false
    t.integer "possible_votes", null: false
    t.string "whip_guess", limit: 10, null: false
    t.datetime "created_at"
    t.datetime "updated_at"
    t.index ["division_id", "party"], name: "division_id", unique: true
  end

  create_table "wiki_motions", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.text "text_body", null: false
    t.integer "user_id", null: false
    t.integer "division_id"
    t.datetime "created_at"
    t.datetime "updated_at"
    t.boolean "ai_assisted"
    t.string "ai_model"
    t.index ["ai_model"], name: "index_wiki_motions_on_ai_model"
    t.index ["division_id"], name: "index_wiki_motions_on_division_id"
  end
end
