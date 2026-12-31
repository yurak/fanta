# MCP `set_lineup` Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A manager sets or changes a Mantra lineup from the Claude chat, and what is saved is exactly what they were shown.

**Architecture:** `Lineups::Draft` turns ids from the chat into a checked squad with a short code. `check_lineup` prints it, `Lineups::Saver` rebuilds it under a lock on the tour, compares the code and writes. The squad rules move from `LineupsController` to `Lineups::Validator`, shared by the site and MCP.

**Tech Stack:** Rails 8.1, Ruby 3.4.13, gem `mcp` 1.15, HAML, RSpec.

**Spec:** `docs/superpowers/specs/2026-12-28-mcp-set-lineup-design.md`

## Global Constraints

- Branch `mcp-my-lineups` (PR #572). Local commits only, one per task, SUBJECT LINE ONLY: no body, no trailer. Never push.
- No comments in Ruby application code; reasoning goes to `docs/MCP.md`. Comments elsewhere in English.
- Every record is reached through `user.teams`. A foreign id and a missing id give the same message.
- Tool output is English text. An expected refusal is `MCP::Tool::Response.new(content, error: true)`, never an exception.
- Never use `mantra_test` or `mantra_development` for specs, and never run two rspec processes on one database. Create `mantra_test_mcp1`
  and load the schema from a copy without the `pg_stat_statements` line: `RAILS_ENV=test SCHEMA=<copy> DATABASE_URL=postgresql://localhost/mantra_test_mcp1`.
- Edit `db/schema.rb` by hand: the version and the new column only.
- After locale edits run `bundle exec i18n export`. RuboCop with `--no-server`.
- Per task: the specs it names plus RuboCop on touched files. Full suite, sharded over four databases, once in Task 6.

## Review Focus

- The tour is locked between `check_lineup` and `set_lineup`: nothing is written, the answer says the tour is closed (Task 3).
- A player is sold after `check_lineup`: refused as not in the squad, the old lineup is intact (Task 3).
- An expanded-bench tour, where the whole squad is listed instead of 20: the required bench size follows `Lineup#players_count` (Task 2, 5).
- A team with fewer players than required: `lineup_options` says so instead of sending Claude into a loop (Task 5).
- Replacing a lineup whose rows are stored out of order: main and bench come back in the order that was sent (Task 3).

---

### Task 1: Shared squad rules

**Files:**
- Create: `app/services/lineups/validator.rb`, `spec/services/lineups/validator_spec.rb`
- Modify: `app/controllers/lineups_controller.rb` (`invalid_players?` and its private helpers)

**Interfaces:**
- Produces: `Lineups::Validator.call(team, tour, player_ids, required_count) -> Array<Symbol>`, empty when valid. Symbols:
  `:incomplete` (wrong count, a blank or an unknown id), `:duplicates`, `:outside_pool`, `:national_limits`. Ids may be strings or nil;
  `player_ids` may be nil. `:incomplete` is returned alone, because the other rules need complete ids.

- [ ] **Step 1: Failing specs**, one example per case, each asserting the exact array: a full valid squad `[]`; nil; 19 of 20; a blank id; an unknown id; the same id twice `[:duplicates]`; a player of another team `[:outside_pool]`; string ids `[]`; a fanta tour with a player outside the round `[:outside_pool]`; a national tour over `max_country_players` `[:national_limits]`; a national tour with too few national teams `[:national_limits]`.
- [ ] **Step 2: Run** `bundle exec rspec spec/services/lineups/validator_spec.rb`. Expected: FAIL, `uninitialized constant Lineups::Validator`.
- [ ] **Step 3: Implement** by moving `players_incomplete?`, `players_outside_pool?`, `pool_scope`, `invalid_players_count?` and `duplicate_players` out of the controller with their logic unchanged. In the controller `invalid_players?(count)` becomes `Lineups::Validator.call(team, tour, players_ids, count).any?`; `players_ids` stays.
- [ ] **Step 4: Run** the new spec and `spec/requests/lineups_spec.rb`. Expected: PASS with `lineups_spec.rb` unedited; that proves the site behaves as before.
- [ ] **Step 5: Commit** `Move the lineup squad rules to a shared validator`

### Task 2: Draft of a lineup

**Files:**
- Create: `app/services/lineups/draft.rb`, `spec/services/lineups/draft_spec.rb`

**Interfaces:**
- Consumes: `Lineups::Validator.call(team, tour, player_ids, required_count)`
- Produces:
  - `Lineups::Draft.new(user, team_id:, tour_id:, module_name:, main:, bench:)`
  - `#errors -> Array<String>`, `#warnings -> Array<String>`, `#code -> String` (12 hex characters)
  - `#main_slots -> Array<Lineups::Draft::Placement>`, `Placement = Struct(:slot, :player, :malus)`, in slot order
  - `#bench_players -> Array<Player>` in the order sent
  - `#team`, `#tour`, `#team_module`, `#current_lineup` (each may be nil)
  - class methods `.find_team(user, id)` and `.find_tour(team, id)`, reused by Task 5

Lookups: `user.teams.find_by(id:)`; the tour by id and `league_id: team.league_id`; the module by name with slots. The first failing group is returned alone: lookup, then tour state, then squad, then positions. Exact messages:

| Case | Message |
|---|---|
| team missing or foreign | `Team 5 was not found among your teams.` |
| tour missing or of another league | `Tour 9 was not found in this team's league.` |
| not `set_lineup?` | `Tour 9 is closed for lineups.` |
| `tour.fanta?` | `Fanta lineups can only be set on the site.` |
| unknown module | `Module "9-9-9" does not exist. Available: 3-4-1-2, 3-4-2-1, …` (sorted) |
| `main` is not 11 | `The main squad needs 11 players, got 10.` |
| bench size | `The bench needs 9 players, got 8.` (`players_count - 11`) |
| `:duplicates` | `Used more than once: Mike Maignan (12).` |
| `:outside_pool` | `Not in this team's squad: 77.` |
| `:incomplete` from the validator | `Unknown player ids: 999999.` |
| `:national_limits` | `The national team limits of this tour are not met.` |
| position | `Mike Maignan (12) cannot play CB (slot 3).` unless `slot.positions_with_malus` intersects `player.position_names` |

Warnings: `The first bench player is not a goalkeeper.` (`Lineups::BenchKeeper.keeper?`); `This replaces the lineup saved at 2026-12-27 21:10.` (user's time zone). Malus: `Scores::PositionMalus::Counter.call(slot.position, player.position_names)`. Position labels follow `user.ital_pos_naming`, as in `McpTools::MyLineups#position`.

Code: the first 12 hex characters of SHA-256 over team id, tour id, module id, `main`, `bench`, and the current lineup's id and `updated_at.iso8601(6)`.

- [ ] **Step 1: Failing specs**: one example per table row with the exact message; malus 0 and 1.5; both warnings and none; an expanded tour whose required bench is squad size minus 11; the code is stable for the same input and changes when two bench players swap, when the module changes and when the current lineup is touched.
- [ ] **Step 2: Run** `bundle exec rspec spec/services/lineups/draft_spec.rb`. Expected: FAIL, `uninitialized constant Lineups::Draft`.
- [ ] **Step 3: Implement.** Load players once with `:positions` and `:club`; add a spec that the query count is the same for 20 and 26 players.
- [ ] **Step 4: Run** the spec. Expected: PASS.
- [ ] **Step 5: Commit** `Check a lineup draft before saving it`

### Task 3: Saving the draft

**Files:**
- Create: `app/services/lineups/saver.rb`, `spec/services/lineups/saver_spec.rb`

**Interfaces:**
- Consumes: `Lineups::Draft`
- Produces: `Lineups::Saver.call(user, attributes, code) -> Lineups::Saver::Result`, `Result = Struct(:lineup, :errors)`; `attributes` are the keyword arguments of `Draft.new`.

Order matters: open a transaction, take `Tour.lock.find_by(id: attributes[:tour_id])`, and only then build the `Draft`, so its checks and its code see the state under the lock. `Tours::Manager` closes a tour with an UPDATE of the same row, so it either waits or is already visible. A wrong code gives `The lineup or its players changed since the check. Run check_lineup again.`

Create: `Lineup` with `creation_type: :manual`. Replace: update the module and `last_edited_at` and destroy the old `match_players`. Then in both cases create the rows in order, main first, with `real_position: slot.position` for main and nil for the bench, and `round_player: RoundPlayer.for_round(tour.tournament_round, player)`. The order of ids is the order of the bench everywhere in the app.

- [ ] **Step 1: Failing specs**: creates 20 rows in the order sent; replaces an existing lineup keeping its id and moving `last_edited_at`; restores the order when the old rows were created bench first; a wrong code, a tour locked after the check, and a player sold after the check each return errors and leave `match_players` ids unchanged; a failure on the last row rolls everything back; parity: `(real_position, round_player_id)` pairs equal those from `POST team_lineups_path` with the same players.
- [ ] **Step 2: Run** `bundle exec rspec spec/services/lineups/saver_spec.rb`. Expected: FAIL, `uninitialized constant Lineups::Saver`.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** the spec. Expected: PASS.
- [ ] **Step 5: Commit** `Save a checked lineup draft`

### Task 4: Permission to change lineups

**Files:**
- Create: `db/migrate/20261228100000_add_mcp_write_enabled_to_user_profiles.rb`
- Modify: `db/schema.rb`, `app/models/user.rb`, `app/controllers/mcp_tokens_controller.rb`, `config/routes.rb`, `app/views/users/_claude_section.html.haml`, `config/locales/{en,ua}.yml`, `app/client/locales/locales.json` (generated)
- Test: `spec/models/user_spec.rb`, `spec/requests/mcp_tokens_spec.rb`, `spec/requests/users_spec.rb`

**Interfaces:**
- Produces: `user_profiles.mcp_write_enabled` (boolean, default false, null false); `User#mcp_write_enabled? -> true | false`, true only when `mcp_enabled` is on as well; `PATCH /mcp_token` with `write_enabled`, redirecting to the profile.

The switch goes through `McpTokensController`, not `UsersController#update`, because that action skips the CSRF check. Texts (en / ua):
- `claude_subtitle`: "Ask Claude about your lineups for the next round." / "Запитуйте Claude про свої склади на наступний тур."
- `claude_write`: "Let Claude change my lineups" / "Дозволити Claude змінювати мої склади"
- `claude_write_on`: "Claude can set and change your lineups. It shows the lineup before saving." / "Claude може виставляти й змінювати ваші склади. Перед збереженням він показує склад."
- `claude_write_off`: "Claude can only read your lineups." / "Claude може лише читати ваші склади."
- `claude_once`: end with "Anyone who has it can see your lineups, and change them if you allow that below." / "Кожен, хто його має, бачитиме ваші склади, а якщо ви дозволите нижче, то й змінюватиме їх."

- [ ] **Step 1: Failing specs**: off by default; on; on while the admin access is off gives false; `PATCH` turns it on and off; `PATCH` answers 403 without admin access and redirects a visitor to sign in; `PUT /users/:id` with `mcp_write_enabled` changes nothing; the section shows the current state and offers the opposite.
- [ ] **Step 2: Run** the three specs. Expected: FAIL on the missing column and route.
- [ ] **Step 3: Implement** with the same `checkbox-block` markup as the Telegram switch, inside a `button_to` form so the CSRF token is sent.
- [ ] **Step 4: Run** the specs, then migrate, roll back and migrate again on the throwaway database. Expected: PASS and no other change in `db/schema.rb`.
- [ ] **Step 5: Commit** `Let managers allow Claude to change lineups`

### Task 5: Reading tools

**Files:**
- Create: `app/services/mcp_tools/lineup_options.rb`, `app/services/mcp_tools/check_lineup.rb`, `app/services/mcp_tools/draft_schema.rb` and their specs
- Modify: `app/services/mcp_tools/my_lineups.rb`, `app/controllers/mcp_controller.rb`, `spec/services/mcp_tools/my_lineups_spec.rb`, `spec/requests/mcp_spec.rb`

**Interfaces:**
- Consumes: `Lineups::Draft`
- Produces: `McpTools::LineupOptions`, `McpTools::CheckLineup`; `McpTools::DraftSchema::PROPERTIES` and `REQUIRED` for `team_id`, `tour_id`, `module`, `main`, `bench`; `McpTools::DraftSchema.attributes(arguments) -> Hash` for `Draft.new` (`module` becomes `module_name`)

In `my_lineups` the team line becomes `Team: Dynamo (team_id 5, tour_id 9)`; nothing else changes. Schema: `main` is an array of integers with `minItems` and `maxItems` 11, `bench` an array of integers. Both tools are read-only and idempotent.

`lineup_options` text:

```
Team: Dynamo (team_id 5) | tour_id 9 | Serie A (A1) | round 14 | deadline 2026-12-30 14:30 (Europe/Kyiv)
Main: 11 players in slot order. Bench: 9 players in substitution order, a goalkeeper first.
Modules:
4-3-3: 1 GK, 2 RB, 3 CB, 4 CB, 5 LB, 6 DM, 7 DM/CM, 8 CM, 9 W/FW, 10 W/FW, 11 FW/ST
Squad:
12 | Mike Maignan | GK | Milan | vs Inter (home)
```

A club without a match prints `no match`. A squad smaller than required adds `The squad has 18 players, 20 are needed: a lineup cannot be set.` Lookup, closed and fanta refusals use the messages from Task 2.

Both `lineup_options` and `check_lineup` carry the line `Injuries and suspensions are not known here: look up current team news before proposing a lineup, or tell the user to check them.`: the last line of `lineup_options`, and in `check_lineup` the line right before `Nothing is saved yet.`

`check_lineup` text: the team line, `Module: 4-3-3`, `Main:` with `- 1 GK Mike Maignan (Milan)` and ` | malus 1.5` when it is not zero, `Bench:` numbered, `Warnings:` when there are any, and the last two lines `Nothing is saved yet. Show this lineup to the user and save it only after they agree.` and `code: 1a2b3c4d5e6f`.

- [ ] **Step 1: Failing specs**: exact text of both tools for a small fixed squad; home, away and `no match`; a squad that is too small; an expanded tour; all errors joined by newlines with `error?` true and no code; a constant query count in `lineup_options` for 20 and 26 players; `tools/list` returns `my_lineups`, `lineup_options`, `check_lineup`, all with `readOnlyHint` true; a foreign `team_id` through `POST /mcp` reveals no player name.
- [ ] **Step 2: Run** the specs. Expected: FAIL on the missing constants and the old `my_lineups` line.
- [ ] **Step 3: Implement.** Take opponents from the round's `tournament_matches`, loaded once with both clubs.
- [ ] **Step 4: Run** the specs. Expected: PASS.
- [ ] **Step 5: Commit** `Let Claude see the squad and check a lineup`

### Task 6: `set_lineup`, docs and the live check

**Files:**
- Create: `app/services/mcp_tools/set_lineup.rb`, `spec/services/mcp_tools/set_lineup_spec.rb`
- Modify: `app/controllers/mcp_controller.rb`, `spec/requests/mcp_spec.rb`, `docs/MCP.md`

**Interfaces:**
- Consumes: `Lineups::Saver.call(user, attributes, code)`, `User#mcp_write_enabled?`, `McpTools::DraftSchema`
- Produces: `McpTools::SetLineup`; its schema is the draft schema plus a required `code`

Annotations: `read_only_hint: false, destructive_hint: true, idempotent_hint: false, open_world_hint: false`. The description says to call it only after the user has seen the `check_lineup` result and agreed. Without permission: `Changing lineups is turned off. The manager can allow it in the profile, section "Claude".` with `error: true`. Success: `Saved.` and the same lineup text as `check_lineup`, without a code. Log one line: `[mcp] lineup saved user=1 team=5 tour=9 lineup=77`. The server gets `instructions`: call `my_lineups`, `lineup_options`, `check_lineup`, show the result, wait for agreement, call `set_lineup`.

- [ ] **Step 1: Failing specs**: saves over `POST /mcp` with a code taken from `check_lineup`; a second call with the same code is refused, because the lineup has changed; refused without permission, with a wrong code, for a foreign team and for a locked tour, and the lineup count stays the same each time; annotations; `initialize` returns the instructions.
- [ ] **Step 2: Run** the specs. Expected: FAIL, `uninitialized constant McpTools::SetLineup`.
- [ ] **Step 3: Implement**, then update `docs/MCP.md`: the tool table, the permission, why there is a code, why the tour is locked, why fanta is refused.
- [ ] **Step 4: Full check.** Four rspec shards on four databases (308 spec files plus the new ones) and RuboCop. Expected: 0 failures, no offenses.
- [ ] **Step 5: Live check** on a throwaway database with a made-up manager. `claude -p` with the MCP config is asked to propose a lineup: nothing is saved. In a resumed session it is told "так, зберігай": the lineup is saved. Compare with the database and open the tour page in headless Chrome. Turn the switch off: `set_lineup` is refused.
- [ ] **Step 6: Commit** `Let managers set a lineup from the chat`
