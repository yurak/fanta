# Lineup Assistant Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task.

**Goal:** An admin asks an LLM on his own team page whom to field and who is unavailable, and gets a verified answer.

**Architecture:** The daily FotMob schedule pass also stores absences. A question row is answered by an ActiveJob that builds a JSON context, calls Claude once with a structured output, and verifies the lineup in Ruby. The team page renders everything server-side and polls an HTML fragment.

**Tech Stack:** Rails 8.1, Ruby 3.4, PostgreSQL, HAML + jQuery, RSpec, `anthropic` gem 2.25.0 (already in the Gemfile, uncommitted; Task 2 commits it).

**Spec:** docs/superpowers/specs/2026-12-27-lineup-assistant-design.md

## Global Constraints
- Follow `CLAUDE.md`. No comments in Ruby application code; comments elsewhere are in English.
- Commit messages are a subject line only: imperative, sentence case, no body, no trailer. Never push.
- Never print, log or commit anything from `.env*`. Never call the real Anthropic API or FotMob from specs.
- **Test database:** `mantra_test` is not accessible. Prefix every rspec/rails test command with
  `RAILS_ENV=test DATABASE_URL=postgresql://localhost/mantra_test_assistant`. After editing `db/schema.rb`
  run `bin/rails db:schema:load` with that prefix. Never run two rspec processes at once.
- **Do not run `db:migrate` on development.** That database holds another branch's tables and the dump
  would pull them into `db/schema.rb`. Write the migration AND edit `db/schema.rb` by hand (tables in
  alphabetical order, `version:` set to the newest migration, foreign keys in the list at the end).
- RuboCop: `bundle exec rubocop --no-server <paths>`; do not pipe it. Do not add rubocop:disable.
- Locales: edit `config/locales/{en,ua}.yml`, then `RAILS_ENV=test bundle exec i18n export` (with the DATABASE_URL).
- Limits, verbatim: question 3..500 characters; 20 questions per user per rolling 24 hours; one pending per team; pending expires after 5 minutes; history shows 5.

## Review Focus
- FotMob lists home and away in the opposite order to ours: sync must not wipe the other club's absences (Task 1).
- Lineup block missing from the page: stored absences stay (Task 1).
- Model returns a player of another team, a duplicate or an absent player: never shown as a lineup (Task 2).
- Question or answer containing HTML: rendered escaped (Task 3).
- Team without a league or without a next tour: the page renders and offers no form (Task 3).

---

### Task 1: Player absences

**Files:** Create `db/migrate/20261227120000_create_player_absences.rb`, `app/models/player_absence.rb`, `app/services/player_absences/syncer.rb`, `spec/factories/player_absence.rb`, `spec/services/player_absences/syncer_spec.rb`, `spec/models/player_absence_spec.rb`. Modify `db/schema.rb`, `app/models/player.rb`, `app/services/scores/injectors/fotmob_match.rb`, `spec/services/scores/injectors/fotmob_match_spec.rb`.

**Produces:**
- Table `player_absences`: `player_id` bigint not null, unique index, FK; `kind` integer not null default 0; `expected_return` string not null default `''`; timestamps.
- `PlayerAbsence`: `belongs_to :player`; `enum :kind, { other: 0, injury: 1, suspension: 2 }`.
- `Player has_one :player_absence, dependent: :destroy`.
- `PlayerAbsences::Syncer.call(match, lineup)`: `match` a `TournamentMatch`, `lineup` the Hash at `content.lineup` or nil. Returns true when synced, false when there is no data.

- [ ] Write failing syncer specs: stores an injury with its `expectedReturn`; stores a suspension; an unknown `type` becomes `other`; an update changes the existing row, not a second one; `updated_at` moves on an unchanged absence (the page shows it as "checked at"); a player of either club no longer listed loses his row; a player of a third club keeps his; a side without the `unavailable` key counts as nobody missing; nil lineup, or a missing/blank `homeTeam` or `awayTeam`, returns false and deletes nothing; sides swapped relative to host/guest gives the same result; unknown fotmob ids are ignored.
- [ ] Implement in one transaction: collect both sides, resolve by `players.fotmob_id`, upsert, delete the rows of players whose CURRENT `club_id` is host or guest and who are not listed. A listed player at a different club of ours is still stored.
- [ ] In `FotmobMatch`, override the private `refresh_schedule`: `super`, then sync unless the tournament is national or `correct_round?` is false. Specs: `run_mode: :schedule` stores an absence; the wrong round does not; a live/final run does not.
- [ ] Run the new specs and `spec/services/scores spec/services/tours`, then RuboCop on touched files. Commit: `Store injured and suspended players from FotMob`

### Task 2: Answering a question

**Files:** Create `db/migrate/20261227120100_create_assistant_questions.rb`, `app/models/assistant_question.rb`, `app/services/lineup_assistant/{client,context,lineup_verifier,answerer}.rb`, `app/jobs/lineup_assistant/answer_job.rb`, factory and specs for each. Modify `db/schema.rb`, `app/models/team.rb`, `app/models/user.rb`, `Gemfile`, `Gemfile.lock`.

**Consumes:** `Player#player_absence` (Task 1).

**Produces:**
- Table `assistant_questions`: FKs `team_id`, `user_id`, `tour_id` not null; `question` text not null; `status` integer not null default 0; `reply` text; `formation` string; `lineup` jsonb not null default `[]`; `risks` jsonb not null default `[]`; `lineup_rejected` boolean not null default false; `error` string; `model` string; `input_tokens`, `output_tokens` integer not null default 0; timestamps; index `[team_id, tour_id, created_at]`.
- `AssistantQuestion`: `enum :status, { pending: 0, answered: 1, failed: 2 }`; constants `DAILY_LIMIT = 20`, `HISTORY_SIZE = 5`, `PENDING_TIMEOUT = 5.minutes`; strips the question, validates length 3..500; scopes `recent` (newest first, limit HISTORY_SIZE), `in_progress` (pending and younger than the timeout), `last_day`; `#stale?` (pending and older). `Team` and `User` `has_many :assistant_questions, dependent: :destroy`; so does `Tour`.
- `lineup` items: `{ "slot" => Integer slot number, "position" => slot position, "player_id" => Integer, "malus" => Float }`, in slot order.
- `LineupAssistant::Context.call(team, tour) -> Hash` ready for `to_json`.
- `LineupAssistant::Client.call(system:, prompt:) -> LineupAssistant::Client::Reply` (`Data` with `payload` Hash with string keys, `model`, `input_tokens`, `output_tokens`); raises `LineupAssistant::Client::Error`.
- `LineupAssistant::LineupVerifier.new(team, payload)` with `#errors` (Array of English strings), `#empty?`, `#lineup` (items above).
- `LineupAssistant::Answerer.call(question)`; `LineupAssistant::AnswerJob.perform_later(question)`.

- [ ] Context: `tour` (number, deadline iso8601), `fantasy_opponent`, `formations` (every TeamModule: name, slots as `{number, positions, allowed_positions}`), `players` (each squad member: id, name, positions, club, `match` `{opponent, venue home|away, kickoff_utc, opponent_table_position}` or nil when his club has no match in the round, `absence` `{kind, expected_return}` or nil, `season` `{appearances, average_score}`, `last_rounds` = up to 5 latest rounds of the team's tournament this season before this one, with a deadline in the past, as `{round, minutes, score, in_squad}`; a round without a row is absent), `current_lineup` (formation and starting player ids if a lineup is saved), `availability_checked_at` (`tour.tournament_round.schedule_refreshed_at` iso8601 or nil), `previous_questions` (up to 3 answered for this tour: question, reply). Use `RoundPlayer#result_score` for scores. Preload: a spec asserts the query count is the same for 3 and for 10 players.
- [ ] Client: `Anthropic::Client.new(api_key:, timeout: 120, max_retries: 1)`; key from `Rails.application.credentials.dig(Rails.env.to_sym, :anthropic, :api_key).presence || ENV['ANTHROPIC_API_KEY'].presence`, raising Error when absent. Call `client.beta.messages.create(model: :'claude-opus-5-6', max_tokens: 16_000, system_:, messages: [{ role: 'user', content: prompt }], output_config: { effort: :medium, format_: { type: :json_schema, schema: SCHEMA } }, betas: ['server-side-fallback-2026-07-01'], fallbacks: :default)`. SCHEMA, all keys required, `additionalProperties: false`: `reply` string, `formation` string, `lineup` array of `{slot: integer, player_id: integer}`, `risks` array of strings. Accept only `stop_reason == :end_turn`; read the LAST text block; turn `Anthropic::Errors::APIError`, `JSON::ParserError` and any other stop reason into Error. Stub HTTP with WebMock and assert the sent JSON has `output_config.format.type == 'json_schema'`, no user data, and that the key never appears in an Error message.
- [ ] Verifier: rules from the spec; malus via `Scores::PositionMalus::Counter`. An empty lineup is valid and `empty?`. One spec per rule.
- [ ] Answerer: system prompt (constant, English) tells the model: it advises on a fantasy football lineup; use only the supplied data, never outside knowledge about injuries or form, and say so when data is missing; an absence is certain, a null `match` means the player cannot score; prefer players who actually play (minutes); a position malus is subtracted from the score; if availability was never checked, warn; fill `lineup` and `formation` only when the question calls for a full lineup, else empty array and empty string; plain text with no Markdown; at most 150 words; at most 4 risks; the language of the reply. Prompt = context JSON + the question, in separate tagged blocks. Language is from `question.user.locale` (`ua` → Ukrainian, `en` → English). On verifier errors call once more with the errors appended; still invalid → save the reply with an empty lineup, empty formation and `lineup_rejected: true`. Tokens are summed over calls. Any StandardError → `failed`, `error` = class and message truncated to 255, `Rollbar.error`. A question that is not pending is left alone.
- [ ] Before the context, if `tour.league.tournament.live_scores_enabled` and `schedule_refreshed_at` is nil or older than 1 day, call `Tours::ScheduleRefresher.call(tour.tournament_round)`; an error there is reported and does not stop the answer.
- [ ] Run new specs, RuboCop. Commit: `Answer lineup questions with Claude`

### Task 3: Assistant tab

**Files:** Create `app/controllers/assistant_questions_controller.rb`, `app/views/teams/_assistant.html.haml`, `app/views/assistant_questions/_question.html.haml`, `app/helpers/lineup_assistant_helper.rb`, `spec/requests/assistant_questions_spec.rb`. Modify `config/routes.rb`, `app/controllers/teams_controller.rb`, `app/views/teams/_mantra_team.html.haml`, `app/assets/stylesheets/teams.scss`, locales, `spec/requests/teams_spec.rb`, `docs/BACKLOG.md`.

**Consumes:** everything Task 2 produces.

**Produces:** `POST /teams/:team_id/assistant_questions`, `GET /teams/:team_id/assistant_questions/:id` (the question fragment, no layout); `Team#assistant_available_for?(user)`: user is an admin, owns the team, the league is mantra, not national, and `next_round` exists.

- [ ] Request specs: guest → sign-in; a non-admin owner, and an admin on somebody else's team → redirect to the team page, nothing created; valid POST creates a pending question for `team.next_round`, enqueues the job, redirects to `team_path(team, anchor: 'assistant')`; too short, too long, 21st in 24 hours, and a second while one is in progress → alert, nothing created; GET shows pending, answered (with lineup), rejected-lineup, failed and stale states; GET for a question of another team → 404; `<script>` in question and reply is escaped; a failed question does not expose `error`.
- [ ] teams_spec: the tab is present for an admin on his own team, absent for another user and for a team without a league; an absentee is listed with kind and expected return.
- [ ] Tab `#assistant` after Transfers, added to the `known` array of the page script. Order: absentees, form, questions. Absence kind is a coloured badge (CLAUDE.md of the payments branch forbids plain grey status text): injury red, suspension orange. Lineup is a list of rows: slot position, player name linked to his page, malus when positive. Use the existing `position_name` helper for positions.
- [ ] Polling: pending fragments carry `data-poll-url`; the page script fetches it every 3 seconds with jQuery, replaces the fragment, stops when the new one has no `data-poll-url`. No Ruby interpolation in the `:javascript` filter.
- [ ] Copy (ua): tab «Помічник»; «Недоступні гравці»; «Усі гравці команди доступні»; «Дані про травми ще не оновлювалися»; «Перевірено %{time}»; badges «Травма», «Дискваліфікація», «Недоступний»; placeholder «Кого поставити на наступний тур?»; button «Запитати»; «Аналізую склад, це може тривати до хвилини»; «Ризики»; «Запропонований склад не пройшов перевірку, тому показано лише текст»; «Не вдалося отримати відповідь. Спробуйте ще раз»; «Це порада ШІ, остаточне рішення за вами»; alerts for length, daily limit, and one in progress. English equivalents.
- [ ] Works at phone width (the page has `max-device-width` blocks in teams.scss).
- [ ] BACKLOG: in "Player statuses" note that the data now lives in `player_absences`, and only the lineup page is left.
- [ ] Export locales, run new specs, then the full suite and full RuboCop once. Commit: `Add the lineup assistant tab to the team page`
