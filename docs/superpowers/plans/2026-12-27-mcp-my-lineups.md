# MCP `my_lineups` Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A manager asks Claude for their lineups for the next tour and gets them from the Rails app over MCP.

**Architecture:** `POST /mcp` goes to `McpController`, which resolves the user from a bearer token and hands the request to a stateless Streamable HTTP transport from the `mcp` gem. The only tool, `McpTools::MyLineups`, formats what `Lineups::Upcoming` loads.

**Tech Stack:** Rails 8.1, Ruby 3.4.13, gem `mcp` 1.15, RSpec.

**Spec:** `docs/superpowers/specs/2026-12-27-mcp-my-lineups-design.md`

## Global Constraints

- Branch `mcp-my-lineups`. NEVER `git commit` or `git push`: the user does both. Tasks end with green tests instead.
- Only the token owner's own teams, admins included. Read-only.
- Transport options: `stateless: true, enable_json_response: true`. DNS-rebinding protection stays on.
- Token only in `Authorization: Bearer`; only its SHA-256 is stored.
- Another session shares the local databases. Run specs on a separate one, never on `mantra_test`:
  `export RAILS_ENV=test DATABASE_URL=postgresql://localhost/mantra_test_mcp` (in a subshell; create once with
  `bin/rails db:create db:schema:load`). Never point `DATABASE_URL` at `mantra_development` for specs.
- `mantra_development` already holds tables from other branches, so a schema dump from it pulls them in. `db/schema.rb`
  may change only by the version, the new column and its index.
- RuboCop with `--no-server`.

## Review Focus

- A tour whose round has no deadline: listed last, shown as "deadline not set", no crash (Task 2, 3).
- An open tour in an archived league: not listed (Task 2).
- A slot with two positions (`W/A`) and a user with either naming setting: both positions, in the user's naming (Task 3).
- A regenerated token: the old one stops working at once (Task 1).
- `GET /mcp` and malformed JSON: a 4xx answer, never a 500 (Task 4).

---

### Task 1: Personal token

**Files:**
- Create: `db/migrate/20261227160000_add_mcp_token_digest_to_users.rb`, `lib/tasks/mcp.rake`, `spec/tasks/mcp_spec.rb`
- Modify: `app/models/user.rb`, `db/schema.rb`; Test: `spec/models/user_spec.rb`

**Interfaces:**
- Produces: `User.for_mcp_token(token) -> User | nil`; `User#regenerate_mcp_token! -> String` (plain token)

- [ ] **Step 1: Failing specs**

```ruby
describe '#regenerate_mcp_token!' do
  let(:user) { create(:user) }

  it 'returns a token that finds the user and stores only its digest' do
    token = user.regenerate_mcp_token!
    expect(described_class.for_mcp_token(token)).to eq(user)
    expect(user.reload.mcp_token_digest).to eq(Digest::SHA256.hexdigest(token))
  end

  it 'invalidates the previous token' do
    old = user.regenerate_mcp_token!
    user.regenerate_mcp_token!
    expect(described_class.for_mcp_token(old)).to be_nil
  end

  it 'finds nobody by a blank token' do
    user
    expect([nil, ''].map { |t| described_class.for_mcp_token(t) }).to eq([nil, nil])
  end
end
```

  In `spec/tasks/mcp_spec.rb`, following `spec/tasks/teams_spec.rb`: `mcp:token` with a known email prints a token
  that `User.for_mcp_token` resolves to that user; with an unknown email it aborts (`SystemExit`).

- [ ] **Step 2: Run both files.** Expected: FAIL, undefined method / unknown task.
- [ ] **Step 3: Implement.** Column `mcp_token_digest` (string, null allowed) with a unique index. Token is
  `SecureRandom.hex(32)`, saved with `update_column`-style write so an old profile that fails validation still gets one.
  The rake task is `mcp:token[email]`.
- [ ] **Step 4: Run both files.** Expected: PASS. Check `git diff db/schema.rb` against the constraint above.

### Task 2: `Lineups::Upcoming`

**Files:** Create `app/services/lineups/upcoming.rb`, `spec/services/lineups/upcoming_spec.rb`

**Interfaces:**
- Produces: `Lineups::Upcoming.call(user) -> Array<Entry>`, `Entry = Struct(:league, :tour, :team, :lineup)`, `lineup` nil
  when not set. Associations are preloaded down to `lineup.match_players → round_player → club, player`.

- [ ] **Step 1: Failing specs**, one example each:
  - returns the lineup of the user's team in a `set_lineup` tour
  - returns an entry with `lineup: nil` when the team has none
  - returns `[]` for `inactive`, `locked`, `postponed` and `closed` tours
  - skips an archived league
  - never returns another user's team or lineup from the same tour, also when the user is an admin
  - orders by `tournament_round.deadline`, a nil deadline last
  - runs the same number of SQL queries for one league with a lineup as for three (count via `sql.active_record`)
- [ ] **Step 2: Run.** Expected: FAIL, uninitialized constant.
- [ ] **Step 3: Implement.** Start from `user.teams` in active leagues; load tours and lineups in one query each.
- [ ] **Step 4: Run.** Expected: PASS.

### Task 3: `McpTools::MyLineups`

**Files:** Create `app/services/mcp_tools/my_lineups.rb`, `spec/services/mcp_tools/my_lineups_spec.rb`

**Interfaces:**
- Consumes: `Lineups::Upcoming.call(user)`
- Produces: `McpTools::MyLineups < MCP::Tool`, `tool_name 'my_lineups'`, `.call(server_context:) -> MCP::Tool::Response`,
  the user in `server_context[:user]`

- [ ] **Step 1: Failing specs** for the text, with pinned names. Labels are English (Claude answers in the user's
  language). Exact shape:

```
Serie A (A) | round 14 | deadline 2026-12-30 14:30 (Europe/Kyiv)
Team: Dynamo
Module: 3-4-3 | last edited 2026-12-27 21:10
Main:
- GK Mike Maignan (Milan)
- W/FW Rafael Leao (Milan)
Bench:
1. Davide Bartesaghi (Milan)
```

  Also: `LINEUP NOT SET` in place of module and players; `deadline not set`; Italian position names when
  `ital_pos_naming`, otherwise `Slot::POS_MAPPING`; `not_in_squad` players absent from the bench; a player without a
  club; `No tours are open for lineups right now.` when there are no entries; annotations read-only and non-destructive.
- [ ] **Step 2: Run.** Expected: FAIL, uninitialized constant.
- [ ] **Step 3: Implement.** League title is `league.division_with_name`, club is `round_player.related_club`, zone is
  `user.iana_time_zone`. Main and bench are split in memory by `real_position`, each ordered by id: the scopes would
  query per lineup.
- [ ] **Step 4: Run.** Expected: PASS. Take the expected position labels from `Slot::POS_MAPPING`, not from the sample.

### Task 4: `/mcp` endpoint

**Files:** Modify `Gemfile`, `Gemfile.lock`, `config/routes.rb`; create `app/controllers/mcp_controller.rb`,
`spec/requests/mcp_spec.rb`. Add the gem (`gem 'mcp', '~> 1.15'`) before Task 3, which needs `MCP::Tool`.

**Interfaces:**
- Consumes: `User.for_mcp_token`, `McpTools::MyLineups`
- Produces: `POST|GET|DELETE /mcp`

- [ ] **Step 1: Failing request specs** with `host! 'localhost'` and
  `Accept: application/json, text/event-stream`:
  - no token, wrong token, and a valid token in the query string: `401` with `WWW-Authenticate: Bearer`
  - `initialize`: 200 with `serverInfo.name` equal to `mantrafootball`
  - `tools/list`: exactly `my_lineups`, `readOnlyHint` true
  - `tools/call`: contains the user's own player, does not contain the rival's player from the same tour
  - `GET /mcp` and a malformed JSON body: 4xx
  - `Host: evil.example`: 403
- [ ] **Step 2: Run.** Expected: FAIL, no route.
- [ ] **Step 3: Implement** on `ActionController::API`, with `current_user` public so lograge records `user_id`. Build
  server and transport per request, call `transport.handle_request(request)`, copy status, headers and body over.
  Report tool exceptions to Rollbar through `MCP::Configuration#exception_reporter`; the SDK would swallow them.
- [ ] **Step 4: Run.** Expected: PASS.

### Task 5: Real check and documentation

**Files:** Create `docs/MCP.md`; modify `CLAUDE.md` only if a non-obvious rule turned up

- [ ] **Step 1:** Apply only this migration to `mantra_development`
  (`bin/rails db:migrate:up VERSION=20261227160000`) and restore any unrelated change in `db/schema.rb`.
- [ ] **Step 2:** Start this worktree's server on port 3355 (3333 and 3344 are taken by other checkouts), create a token,
  call `tools/call` with curl and compare one lineup with the same page on the site.
- [ ] **Step 3:** `docs/MCP.md`: what the tool returns, how to get a token, the `claude mcp add` command, and what is left
  for production (`allowed_hosts`, deploy, token on the server).
- [ ] **Step 4:** Full rspec on `mantra_test_mcp` and full RuboCop. Expected: 0 failures, no offenses.
