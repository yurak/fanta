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

ActiveRecord::Schema[8.1].define(version: 2026_12_27_130000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pg_stat_statements"

  create_table "article_tags", force: :cascade do |t|
    t.string "name", default: "", null: false
    t.string "color", default: "", null: false
    t.integer "tournament_id"
    t.integer "status", default: 0, null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "articles", force: :cascade do |t|
    t.string "title"
    t.string "summary"
    t.string "description"
    t.string "image_url"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "article_tag_id"
    t.string "internal_image_url"
    t.integer "status", default: 0, null: false
  end

  create_table "assistant_calls", force: :cascade do |t|
    t.bigint "assistant_question_id", null: false
    t.string "model"
    t.string "message_id"
    t.string "stop_reason"
    t.string "error"
    t.integer "input_tokens", default: 0, null: false
    t.integer "output_tokens", default: 0, null: false
    t.decimal "cost", precision: 10, scale: 6
    t.integer "duration_ms", default: 0, null: false
    t.text "system", null: false
    t.text "prompt", null: false
    t.text "response"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["assistant_question_id"], name: "index_assistant_calls_on_assistant_question_id"
  end

  create_table "assistant_questions", force: :cascade do |t|
    t.bigint "team_id", null: false
    t.bigint "user_id", null: false
    t.bigint "tour_id", null: false
    t.text "question", null: false
    t.integer "status", default: 0, null: false
    t.text "reply"
    t.string "formation"
    t.jsonb "lineup", default: [], null: false
    t.jsonb "risks", default: [], null: false
    t.boolean "lineup_rejected", default: false, null: false
    t.string "error"
    t.string "model"
    t.integer "input_tokens", default: 0, null: false
    t.integer "output_tokens", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["team_id", "tour_id", "created_at"], name: "index_assistant_questions_on_team_tour_created_at"
    t.index ["tour_id"], name: "index_assistant_questions_on_tour_id"
    t.index ["user_id"], name: "index_assistant_questions_on_user_id"
  end

  create_table "auction_bids", force: :cascade do |t|
    t.bigint "auction_round_id"
    t.bigint "team_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "status", default: 0
    t.boolean "player_bids_locked", default: false, null: false
    t.index ["auction_round_id", "team_id"], name: "index_auction_bids_on_round_and_team_unique", unique: true, where: "(auction_round_id IS NOT NULL)"
    t.index ["auction_round_id"], name: "index_auction_bids_on_auction_round_id"
    t.index ["team_id"], name: "index_auction_bids_on_team_id"
  end

  create_table "auction_rounds", force: :cascade do |t|
    t.bigint "auction_id"
    t.integer "number"
    t.datetime "deadline", precision: nil
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "status", default: 0
    t.boolean "basic", default: false, null: false
    t.index ["auction_id"], name: "index_auction_rounds_on_auction_id"
  end

  create_table "auctions", force: :cascade do |t|
    t.bigint "league_id"
    t.integer "status", default: 0, null: false
    t.integer "number"
    t.datetime "deadline", precision: nil
    t.datetime "event_time", precision: nil
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "sales_count", default: 5, null: false
    t.string "base_date"
    t.index ["league_id"], name: "index_auctions_on_league_id"
  end

  create_table "audits", force: :cascade do |t|
    t.integer "auditable_id"
    t.string "auditable_type"
    t.integer "associated_id"
    t.string "associated_type"
    t.integer "user_id"
    t.string "user_type"
    t.string "username"
    t.string "action"
    t.text "audited_changes"
    t.integer "version", default: 0
    t.string "comment"
    t.string "remote_address"
    t.string "request_uuid"
    t.datetime "created_at", precision: nil
    t.index ["associated_type", "associated_id"], name: "associated_index"
    t.index ["auditable_type", "auditable_id", "version"], name: "auditable_index"
    t.index ["created_at"], name: "index_audits_on_created_at"
    t.index ["request_uuid"], name: "index_audits_on_request_uuid"
    t.index ["user_id", "user_type"], name: "user_index"
  end

  create_table "club_transfer_requests", force: :cascade do |t|
    t.bigint "player_id", null: false
    t.bigint "tm_transfer_id"
    t.integer "old_club_id"
    t.string "old_club_name"
    t.integer "new_club_id"
    t.string "new_club_name"
    t.string "tm_club_id"
    t.date "start_date"
    t.boolean "loan", default: false, null: false
    t.integer "status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["player_id", "tm_transfer_id"], name: "idx_ctr_unique_tm_transfer", unique: true, where: "(tm_transfer_id IS NOT NULL)"
    t.index ["player_id"], name: "index_club_transfer_requests_on_player_id"
    t.index ["status"], name: "index_club_transfer_requests_on_status"
  end

  create_table "club_transfers", force: :cascade do |t|
    t.bigint "player_id", null: false
    t.bigint "old_club_id"
    t.bigint "new_club_id"
    t.string "old_club_name"
    t.string "new_club_name"
    t.date "start_date", null: false
    t.boolean "loan", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "tm_transfer_id"
    t.string "old_tm_club_id"
    t.string "new_tm_club_id"
    t.string "season"
    t.string "fee"
    t.string "market_value"
    t.boolean "upcoming", default: false, null: false
    t.index ["new_club_id"], name: "index_club_transfers_on_new_club_id"
    t.index ["old_club_id"], name: "index_club_transfers_on_old_club_id"
    t.index ["player_id", "new_club_id", "start_date"], name: "idx_club_transfers_unique_with_club", unique: true, where: "(new_club_id IS NOT NULL)"
    t.index ["player_id", "new_club_name", "start_date"], name: "idx_club_transfers_unique_without_club", unique: true, where: "(new_club_id IS NULL)"
    t.index ["player_id", "tm_transfer_id"], name: "idx_club_transfers_unique_tm_transfer", unique: true, where: "(tm_transfer_id IS NOT NULL)"
    t.index ["player_id"], name: "index_club_transfers_on_player_id"
  end

  create_table "clubs", force: :cascade do |t|
    t.string "code"
    t.string "name"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.bigint "tournament_id"
    t.integer "status", default: 0, null: false
    t.string "full_name", default: "", null: false
    t.string "color", default: "181715", null: false
    t.integer "ec_tournament_id"
    t.string "tm_name"
    t.string "tm_url"
    t.text "reserve_clubs", default: "--- []\n"
    t.text "reserve_club_ids", default: "--- []"
    t.bigint "fotmob_id"
    t.index ["code"], name: "index_clubs_on_code", unique: true
    t.index ["ec_tournament_id"], name: "index_clubs_on_ec_tournament_id"
    t.index ["fotmob_id"], name: "index_clubs_on_fotmob_id", unique: true
    t.index ["name"], name: "index_clubs_on_name", unique: true
    t.index ["tournament_id"], name: "index_clubs_on_tournament_id"
  end

  create_table "configurations", force: :cascade do |t|
    t.string "provider"
    t.text "payload"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["provider"], name: "index_configurations_on_provider", unique: true
  end

  create_table "divisions", force: :cascade do |t|
    t.string "level"
    t.integer "number"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "joins", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "tournament_id", null: false
    t.bigint "team_id", null: false
    t.integer "status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "auction_bid_id", null: false
    t.bigint "season_id", null: false
    t.index ["auction_bid_id"], name: "index_joins_on_auction_bid_id"
    t.index ["season_id"], name: "index_joins_on_season_id"
    t.index ["team_id"], name: "index_joins_on_team_id"
    t.index ["tournament_id"], name: "index_joins_on_tournament_id"
    t.index ["user_id", "tournament_id", "season_id"], name: "index_joins_on_user_tournament_season", unique: true
    t.index ["user_id"], name: "index_joins_on_user_id"
  end

  create_table "leagues", force: :cascade do |t|
    t.string "name"
    t.bigint "tournament_id", null: false
    t.integer "status", default: 0
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "tour_difference", default: 0, null: false
    t.bigint "season_id"
    t.decimal "min_avg_def_score", default: "7.0", null: false
    t.decimal "max_avg_def_score", default: "8.0", null: false
    t.integer "transfer_status", default: 0
    t.integer "cloning_status", default: 0, null: false
    t.integer "auction_type", default: 0, null: false
    t.integer "division_id"
    t.integer "promotion", default: 0, null: false
    t.integer "relegation", default: 0, null: false
    t.integer "auction_number", default: 5
    t.integer "auction_step", default: 11, null: false
    t.boolean "demo", default: false, null: false
    t.string "join_code"
    t.boolean "open_for_join", default: false, null: false
    t.boolean "default_for_join", default: false, null: false
    t.index ["join_code"], name: "index_leagues_on_join_code", unique: true
    t.index ["name", "season_id"], name: "index_leagues_on_name_and_season_id", unique: true
    t.index ["season_id"], name: "index_leagues_on_season_id"
  end

  create_table "lineups", force: :cascade do |t|
    t.integer "team_id"
    t.integer "team_module_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "tour_id"
    t.decimal "final_score", precision: 6, scale: 2, default: "0.0"
    t.integer "final_goals"
    t.text "substitutes"
    t.integer "points", default: 0, null: false
    t.integer "position"
    t.integer "creation_type", default: 0, null: false
    t.datetime "last_edited_at", precision: nil
    t.index ["team_id"], name: "index_lineups_on_team_id"
    t.index ["tour_id"], name: "index_lineups_on_tour_id"
  end

  create_table "links", force: :cascade do |t|
    t.string "name"
    t.string "url"
    t.string "description"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.bigint "tournament_id"
    t.index ["tournament_id"], name: "index_links_on_tournament_id"
  end

  create_table "match_players", force: :cascade do |t|
    t.integer "lineup_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "real_position"
    t.decimal "position_malus", default: "0.0"
    t.integer "subs_status", default: 0, null: false
    t.bigint "round_player_id"
    t.string "player_positions"
    t.index ["lineup_id"], name: "index_match_players_on_lineup_id"
    t.index ["round_player_id"], name: "index_match_players_on_round_player_id"
  end

  create_table "matches", force: :cascade do |t|
    t.bigint "tour_id", null: false
    t.bigint "host_id", null: false
    t.bigint "guest_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["guest_id"], name: "index_matches_on_guest_id"
    t.index ["host_id"], name: "index_matches_on_host_id"
    t.index ["tour_id"], name: "index_matches_on_tour_id"
  end

  create_table "national_matches", force: :cascade do |t|
    t.bigint "tournament_round_id"
    t.bigint "host_team_id", null: false
    t.bigint "guest_team_id", null: false
    t.integer "host_score"
    t.integer "guest_score"
    t.string "time", default: "", null: false
    t.string "date", default: "", null: false
    t.string "round_name", default: "", null: false
    t.string "source_match_id", default: "", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "page_url", default: "", null: false
    t.text "missed_players_data"
    t.integer "status", default: 0, null: false
    t.integer "live_minute"
    t.index ["tournament_round_id"], name: "index_national_matches_on_tournament_round_id"
  end

  create_table "national_teams", force: :cascade do |t|
    t.string "name", default: "", null: false
    t.string "code", default: "", null: false
    t.string "color", default: "DB0A23", null: false
    t.integer "status", default: 0, null: false
    t.bigint "tournament_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["code"], name: "index_national_teams_on_code", unique: true
    t.index ["name"], name: "index_national_teams_on_name", unique: true
    t.index ["tournament_id"], name: "index_national_teams_on_tournament_id"
  end

  create_table "notifications", force: :cascade do |t|
    t.bigint "team_id", null: false
    t.string "notifiable_type", null: false
    t.bigint "notifiable_id", null: false
    t.integer "kind", default: 0, null: false
    t.integer "status", default: 0, null: false
    t.integer "priority", default: 1, null: false
    t.datetime "sent_at", precision: nil
    t.string "error_message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "attempts", default: 0, null: false
    t.index ["notifiable_type", "notifiable_id", "status"], name: "index_notifications_on_notifiable_and_status"
    t.index ["notifiable_type", "notifiable_id"], name: "index_notifications_on_notifiable"
    t.index ["status", "priority", "id"], name: "index_notifications_on_status_and_priority"
    t.index ["status"], name: "index_notifications_on_status"
    t.index ["team_id", "notifiable_type", "notifiable_id", "kind"], name: "index_notifications_on_team_notifiable_and_kind", unique: true
    t.index ["team_id"], name: "index_notifications_on_team_id"
  end

  create_table "player_absences", force: :cascade do |t|
    t.bigint "player_id", null: false
    t.bigint "tournament_id", null: false
    t.integer "kind", default: 0, null: false
    t.string "expected_return", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["player_id", "tournament_id"], name: "index_player_absences_on_player_id_and_tournament_id", unique: true
    t.index ["tournament_id"], name: "index_player_absences_on_tournament_id"
  end

  create_table "player_bids", force: :cascade do |t|
    t.bigint "auction_bid_id"
    t.bigint "player_id"
    t.integer "price", default: 1, null: false
    t.integer "status", default: 0, null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["auction_bid_id"], name: "index_player_bids_on_auction_bid_id"
    t.index ["player_id"], name: "index_player_bids_on_player_id"
  end

  create_table "player_positions", force: :cascade do |t|
    t.integer "player_id"
    t.integer "position_id"
    t.datetime "created_at", precision: nil
    t.datetime "updated_at", precision: nil
    t.index ["player_id", "position_id"], name: "player_position"
  end

  create_table "player_requests", force: :cascade do |t|
    t.bigint "player_id"
    t.bigint "user_id"
    t.string "positions"
    t.string "comment"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["player_id"], name: "index_player_requests_on_player_id"
    t.index ["user_id"], name: "index_player_requests_on_user_id"
  end

  create_table "player_season_stats", force: :cascade do |t|
    t.integer "player_id", null: false
    t.integer "season_id", null: false
    t.integer "club_id", null: false
    t.integer "tournament_id", null: false
    t.integer "played_matches", default: 0, null: false
    t.decimal "score", precision: 10, scale: 2, default: "0.0", null: false
    t.decimal "final_score", precision: 10, scale: 2, default: "0.0", null: false
    t.integer "goals", default: 0, null: false
    t.integer "assists", default: 0, null: false
    t.integer "scored_penalty", default: 0, null: false
    t.integer "failed_penalty", default: 0, null: false
    t.integer "cleansheet", default: 0, null: false
    t.integer "missed_goals", default: 0, null: false
    t.integer "missed_penalty", default: 0, null: false
    t.integer "caught_penalty", default: 0, null: false
    t.integer "saves", default: 0, null: false
    t.integer "yellow_card", default: 0, null: false
    t.integer "red_card", default: 0, null: false
    t.integer "own_goals", default: 0, null: false
    t.integer "conceded_penalty", default: 0, null: false
    t.integer "penalties_won", default: 0, null: false
    t.integer "played_minutes", default: 0, null: false
    t.integer "position_price", default: 1, null: false
    t.string "position1"
    t.string "position2"
    t.string "position3"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "sixties", default: 0, null: false
    t.index ["player_id", "season_id", "club_id"], name: "index_player_season_stats_on_player_season_club", unique: true
  end

  create_table "player_teams", force: :cascade do |t|
    t.bigint "player_id"
    t.bigint "team_id"
    t.integer "transfer_status", default: 0
    t.datetime "created_at", precision: nil
    t.datetime "updated_at", precision: nil
    t.index ["player_id"], name: "index_player_teams_on_player_id"
    t.index ["team_id"], name: "index_player_teams_on_team_id"
  end

  create_table "players", force: :cascade do |t|
    t.string "name"
    t.integer "club_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "first_name"
    t.string "nationality"
    t.string "tm_url"
    t.string "pseudonym", default: "", null: false
    t.string "birth_date", default: "", null: false
    t.integer "height"
    t.integer "number"
    t.integer "tm_price"
    t.bigint "national_team_id"
    t.string "avatar_name"
    t.integer "tm_id"
    t.integer "fotmob_id"
    t.integer "sofascore_id"
    t.index ["club_id"], name: "index_players_on_club_id"
    t.index ["fotmob_id"], name: "index_players_on_fotmob_id", unique: true
    t.index ["national_team_id"], name: "index_players_on_national_team_id"
    t.index ["sofascore_id"], name: "index_players_on_sofascore_id", unique: true
    t.index ["tm_id"], name: "index_players_on_tm_id", unique: true
  end

  create_table "positions", force: :cascade do |t|
    t.string "name"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "human_name", default: "", null: false
    t.index ["name"], name: "index_positions_on_name", unique: true
  end

  create_table "results", force: :cascade do |t|
    t.bigint "team_id"
    t.integer "points", default: 0, null: false
    t.integer "scored_goals", default: 0, null: false
    t.integer "missed_goals", default: 0, null: false
    t.integer "wins", default: 0, null: false
    t.integer "draws", default: 0, null: false
    t.integer "loses", default: 0, null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.bigint "league_id"
    t.decimal "total_score", default: "0.0", null: false
    t.text "history", default: "[]"
    t.decimal "best_lineup", default: "0.0", null: false
    t.boolean "title", default: false, null: false
    t.integer "position"
    t.integer "secondary_position"
    t.integer "penalty_points", default: 0, null: false
    t.index ["league_id"], name: "index_results_on_league_id"
    t.index ["team_id"], name: "index_results_on_team_id"
  end

  create_table "round_players", force: :cascade do |t|
    t.bigint "tournament_round_id"
    t.bigint "player_id"
    t.decimal "score", precision: 4, scale: 2, default: "0.0"
    t.decimal "goals", default: "0.0"
    t.decimal "missed_goals", default: "0.0"
    t.decimal "assists", default: "0.0"
    t.decimal "missed_penalty", default: "0.0"
    t.decimal "scored_penalty", default: "0.0"
    t.decimal "caught_penalty", default: "0.0"
    t.decimal "failed_penalty", default: "0.0"
    t.boolean "yellow_card", default: false
    t.boolean "red_card", default: false
    t.decimal "own_goals", default: "0.0"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "cleansheet", default: false
    t.boolean "manual_lock", default: false
    t.integer "played_minutes", default: 0, null: false
    t.decimal "final_score", precision: 6, scale: 2, default: "0.0"
    t.integer "saves", default: 0, null: false
    t.integer "conceded_penalty", default: 0, null: false
    t.integer "penalties_won", default: 0, null: false
    t.integer "club_id"
    t.boolean "in_squad", default: false, null: false
    t.index ["club_id"], name: "index_round_players_on_club_id"
    t.index ["player_id"], name: "index_round_players_on_player_id"
    t.index ["tournament_round_id", "player_id"], name: "index_round_players_on_tournament_round_id_and_player_id", unique: true
    t.index ["tournament_round_id"], name: "index_round_players_on_tournament_round_id"
  end

  create_table "seasons", force: :cascade do |t|
    t.integer "start_year"
    t.integer "end_year"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["end_year"], name: "index_seasons_on_end_year", unique: true
    t.index ["start_year"], name: "index_seasons_on_start_year", unique: true
  end

  create_table "slots", force: :cascade do |t|
    t.integer "number"
    t.string "position"
    t.integer "team_module_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "location", default: "", null: false
    t.index ["team_module_id"], name: "index_slots_on_team_module_id"
  end

  create_table "standings", force: :cascade do |t|
    t.integer "played", default: 0, null: false
    t.integer "wins", default: 0, null: false
    t.integer "draws", default: 0, null: false
    t.integer "losses", default: 0, null: false
    t.integer "goals_for", default: 0, null: false
    t.integer "goals_against", default: 0, null: false
    t.integer "points", default: 0, null: false
    t.bigint "tournament_id", null: false
    t.bigint "season_id", null: false
    t.bigint "club_id"
    t.bigint "fotmob_team_id"
    t.string "team_name", default: "", null: false
    t.integer "position", null: false
    t.string "zone_color", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["club_id"], name: "index_standings_on_club_id"
    t.index ["season_id"], name: "index_standings_on_season_id"
    t.index ["tournament_id", "season_id", "position"], name: "index_standings_on_tournament_season_position", unique: true
    t.index ["tournament_id"], name: "index_standings_on_tournament_id"
  end

  create_table "substitutes", force: :cascade do |t|
    t.bigint "main_mp_id", null: false
    t.bigint "reserve_mp_id", null: false
    t.bigint "in_rp_id", null: false
    t.bigint "out_rp_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "subs_by"
    t.index ["in_rp_id"], name: "index_substitutes_on_in_rp_id"
    t.index ["main_mp_id"], name: "index_substitutes_on_main_mp_id"
    t.index ["out_rp_id"], name: "index_substitutes_on_out_rp_id"
    t.index ["reserve_mp_id"], name: "index_substitutes_on_reserve_mp_id"
  end

  create_table "team_modules", force: :cascade do |t|
    t.string "name"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["name"], name: "index_team_modules_on_name", unique: true
  end

  create_table "teams", force: :cascade do |t|
    t.string "name"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.bigint "user_id"
    t.bigint "league_id"
    t.string "code", default: "", null: false
    t.string "human_name", default: "", null: false
    t.string "logo_url", default: "", null: false
    t.integer "budget", default: 260
    t.integer "transfer_slots", default: 0
    t.bigint "tournament_id"
    t.integer "nav_position"
    t.index ["league_id"], name: "index_teams_on_league_id"
    t.index ["tournament_id"], name: "index_teams_on_tournament_id"
    t.index ["user_id"], name: "index_teams_on_user_id"
  end

  create_table "tg_messages", force: :cascade do |t|
    t.bigint "update_id", null: false
    t.bigint "message_id"
    t.bigint "chat_id"
    t.string "text"
    t.string "username"
    t.string "first_name"
    t.string "last_name"
    t.datetime "date", precision: nil
    t.string "full_data"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "tournament_matches", force: :cascade do |t|
    t.bigint "tournament_round_id"
    t.bigint "host_club_id", null: false
    t.bigint "guest_club_id", null: false
    t.integer "host_score"
    t.integer "guest_score"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "source_match_id", default: "", null: false
    t.string "time", default: "", null: false
    t.string "date", default: "", null: false
    t.string "round_name", default: "", null: false
    t.string "page_url", default: "", null: false
    t.text "base_data"
    t.text "lineups_data"
    t.text "missed_players_data"
    t.integer "status", default: 0, null: false
    t.integer "live_minute"
    t.text "incidents_data"
    t.datetime "absences_checked_at"
    t.index ["guest_club_id"], name: "index_tournament_matches_on_guest_club_id"
    t.index ["host_club_id"], name: "index_tournament_matches_on_host_club_id"
    t.index ["tournament_round_id"], name: "index_tournament_matches_on_tournament_round_id"
  end

  create_table "tournament_rounds", force: :cascade do |t|
    t.bigint "tournament_id"
    t.bigint "season_id"
    t.integer "number"
    t.integer "status", default: 0
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.datetime "deadline", precision: nil
    t.datetime "moderated_at", precision: nil
    t.datetime "schedule_refreshed_at"
    t.index ["season_id"], name: "index_tournament_rounds_on_season_id"
    t.index ["tournament_id"], name: "index_tournament_rounds_on_tournament_id"
  end

  create_table "tournaments", force: :cascade do |t|
    t.string "name"
    t.string "code"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "source_calendar_url", default: "", null: false
    t.integer "lineup_first_goal", default: 72, null: false
    t.integer "lineup_increment", default: 7, null: false
    t.boolean "eurocup", default: false
    t.string "short_name"
    t.string "icon"
    t.integer "source_id"
    t.string "sofa_number", default: "", null: false
    t.boolean "open_join", default: true, null: false
    t.integer "source", default: 0
    t.integer "mode", default: 0, null: false
    t.boolean "skip_round_check", default: false, null: false
    t.boolean "live_scores_enabled", default: false, null: false
    t.string "slug_suffix", default: "", null: false
    t.index ["code"], name: "index_tournaments_on_code", unique: true
  end

  create_table "tours", force: :cascade do |t|
    t.integer "number"
    t.integer "status", default: 0
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.datetime "deadline", precision: nil
    t.bigint "league_id"
    t.bigint "tournament_round_id"
    t.integer "bench_status", default: 0, null: false
    t.boolean "lineups_generated", default: false, null: false
    t.index ["league_id"], name: "index_tours_on_league_id"
    t.index ["tournament_round_id"], name: "index_tours_on_tournament_round_id"
  end

  create_table "transfers", force: :cascade do |t|
    t.bigint "player_id"
    t.bigint "team_id"
    t.bigint "league_id"
    t.integer "price", default: 1, null: false
    t.integer "status", default: 0, null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.bigint "auction_id"
    t.index ["auction_id"], name: "index_transfers_on_auction_id"
    t.index ["league_id"], name: "index_transfers_on_league_id"
    t.index ["player_id"], name: "index_transfers_on_player_id"
    t.index ["team_id"], name: "index_transfers_on_team_id"
  end

  create_table "user_logos", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "url", null: false
    t.integer "status", default: 0, null: false
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["deleted_at"], name: "index_user_logos_on_deleted_at"
    t.index ["status"], name: "index_user_logos_on_status"
    t.index ["user_id"], name: "index_user_logos_on_user_id"
  end

  create_table "user_profiles", force: :cascade do |t|
    t.integer "user_id"
    t.bigint "tg_chat_id"
    t.string "tg_name"
    t.boolean "bot_enabled", default: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "tg_connect_token"
    t.datetime "tg_connect_expires_at", precision: nil
    t.index ["tg_connect_token"], name: "index_user_profiles_on_tg_connect_token", unique: true
    t.index ["user_id"], name: "index_user_profiles_on_user_id"
  end

  create_table "user_titles", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "tournament_id"
    t.bigint "result_id"
    t.integer "championship_number", null: false
    t.string "season"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "team_name"
    t.index ["result_id"], name: "index_user_titles_on_result_id"
    t.index ["tournament_id"], name: "index_user_titles_on_tournament_id"
    t.index ["user_id"], name: "index_user_titles_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.integer "role", default: 0, null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at", precision: nil
    t.datetime "remember_created_at", precision: nil
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "current_sign_in_at", precision: nil
    t.datetime "last_sign_in_at", precision: nil
    t.string "current_sign_in_ip"
    t.string "last_sign_in_ip"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "name", default: "", null: false
    t.integer "active_team_id"
    t.boolean "notifications", default: false, null: false
    t.string "avatar", default: "1", null: false
    t.boolean "ital_pos_naming", default: false, null: false
    t.integer "status", default: 0, null: false
    t.string "confirmation_token"
    t.datetime "confirmed_at", precision: nil
    t.datetime "confirmation_sent_at", precision: nil
    t.string "unconfirmed_email"
    t.string "avatar_url"
    t.integer "locale", default: 0
    t.string "time_zone", default: "UTC", null: false
    t.string "unsubscribe_token"
    t.boolean "subscribed", default: true, null: false
    t.integer "champion_number"
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["unsubscribe_token"], name: "index_users_on_unsubscribe_token", unique: true
  end

  create_table "weekly_team_players", force: :cascade do |t|
    t.bigint "weekly_team_id", null: false
    t.bigint "slot_id", null: false
    t.bigint "round_player_id"
    t.decimal "total"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "player_id"
    t.decimal "max_price"
    t.index ["player_id"], name: "index_weekly_team_players_on_player_id"
    t.index ["round_player_id"], name: "index_weekly_team_players_on_round_player_id"
    t.index ["slot_id"], name: "index_weekly_team_players_on_slot_id"
    t.index ["weekly_team_id", "slot_id"], name: "index_weekly_team_players_on_weekly_team_id_and_slot_id", unique: true
    t.index ["weekly_team_id"], name: "index_weekly_team_players_on_weekly_team_id"
  end

  create_table "weekly_teams", force: :cascade do |t|
    t.integer "number"
    t.string "mode"
    t.text "round_ids"
    t.bigint "team_module_id", null: false
    t.bigint "season_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "source", default: "round", null: false
    t.integer "tournament_id"
    t.index ["season_id"], name: "index_weekly_teams_on_season_id"
    t.index ["team_module_id"], name: "index_weekly_teams_on_team_module_id"
    t.index ["tournament_id"], name: "index_weekly_teams_on_tournament_id"
  end

  create_table "wishlist_players", force: :cascade do |t|
    t.bigint "wishlist_id", null: false
    t.bigint "player_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["player_id"], name: "index_wishlist_players_on_player_id"
    t.index ["wishlist_id", "player_id"], name: "index_wishlist_players_on_wishlist_id_and_player_id", unique: true
    t.index ["wishlist_id"], name: "index_wishlist_players_on_wishlist_id"
  end

  create_table "wishlists", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "tournament_id", null: false
    t.bigint "season_id", null: false
    t.boolean "shared", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["season_id"], name: "index_wishlists_on_season_id"
    t.index ["tournament_id"], name: "index_wishlists_on_tournament_id"
    t.index ["user_id", "tournament_id", "season_id"], name: "index_wishlists_on_user_id_and_tournament_id_and_season_id", unique: true
    t.index ["user_id"], name: "index_wishlists_on_user_id"
  end

  add_foreign_key "assistant_calls", "assistant_questions"
  add_foreign_key "assistant_questions", "teams"
  add_foreign_key "assistant_questions", "tours"
  add_foreign_key "assistant_questions", "users"
  add_foreign_key "auction_bids", "auction_rounds"
  add_foreign_key "auction_bids", "teams"
  add_foreign_key "auction_rounds", "auctions"
  add_foreign_key "auctions", "leagues"
  add_foreign_key "club_transfer_requests", "players"
  add_foreign_key "club_transfers", "clubs", column: "new_club_id"
  add_foreign_key "club_transfers", "clubs", column: "old_club_id"
  add_foreign_key "club_transfers", "players"
  add_foreign_key "clubs", "tournaments"
  add_foreign_key "joins", "auction_bids"
  add_foreign_key "joins", "seasons"
  add_foreign_key "joins", "teams"
  add_foreign_key "joins", "tournaments"
  add_foreign_key "joins", "users"
  add_foreign_key "leagues", "seasons"
  add_foreign_key "links", "tournaments"
  add_foreign_key "match_players", "round_players"
  add_foreign_key "national_matches", "tournament_rounds"
  add_foreign_key "national_teams", "tournaments"
  add_foreign_key "notifications", "teams"
  add_foreign_key "player_absences", "players"
  add_foreign_key "player_absences", "tournaments"
  add_foreign_key "player_bids", "auction_bids"
  add_foreign_key "player_bids", "players"
  add_foreign_key "player_requests", "players"
  add_foreign_key "player_requests", "users"
  add_foreign_key "player_teams", "players"
  add_foreign_key "player_teams", "teams"
  add_foreign_key "players", "national_teams"
  add_foreign_key "results", "leagues"
  add_foreign_key "round_players", "players"
  add_foreign_key "round_players", "tournament_rounds"
  add_foreign_key "standings", "clubs"
  add_foreign_key "standings", "seasons"
  add_foreign_key "standings", "tournaments"
  add_foreign_key "teams", "leagues"
  add_foreign_key "teams", "tournaments"
  add_foreign_key "teams", "users"
  add_foreign_key "tournament_matches", "tournament_rounds"
  add_foreign_key "tournament_rounds", "seasons"
  add_foreign_key "tournament_rounds", "tournaments"
  add_foreign_key "tours", "leagues"
  add_foreign_key "tours", "tournament_rounds"
  add_foreign_key "transfers", "auctions"
  add_foreign_key "transfers", "leagues"
  add_foreign_key "transfers", "players"
  add_foreign_key "transfers", "teams"
  add_foreign_key "user_logos", "users"
  add_foreign_key "user_titles", "results"
  add_foreign_key "user_titles", "tournaments"
  add_foreign_key "user_titles", "users"
  add_foreign_key "weekly_team_players", "players"
  add_foreign_key "weekly_team_players", "round_players"
  add_foreign_key "weekly_team_players", "slots"
  add_foreign_key "weekly_team_players", "weekly_teams"
  add_foreign_key "weekly_teams", "seasons"
  add_foreign_key "weekly_teams", "team_modules"
  add_foreign_key "weekly_teams", "tournaments"
  add_foreign_key "wishlist_players", "players"
  add_foreign_key "wishlist_players", "wishlists"
  add_foreign_key "wishlists", "seasons"
  add_foreign_key "wishlists", "tournaments"
  add_foreign_key "wishlists", "users"
end
