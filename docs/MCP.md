# MCP connector

`/mcp` lets Claude work with a manager's own teams: read their lineups and, if the manager allows it, set them. It is a
stateless Streamable HTTP endpoint (`McpController`, gem `mcp`) with four tools:

| Tool | Writes | Returns |
|------|--------|---------|
| `my_lineups` | no | The user's own teams in every `set_lineup` tour of their active leagues, nearest deadline first, with `team_id` and `tour_id`: module, main squad with positions, bench in order, or `LINEUP NOT SET`. |
| `lineup_options(team_id, tour_id)` | no | The modules with their slots, the squad with player ids, positions, clubs and opponents, and the bench size. |
| `check_lineup(team_id, tour_id, module, main, bench)` | no | The lineup in words with position maluses and warnings, and a code. Or every reason it cannot be saved. |
| `set_lineup(..., code)` | yes | Saves the lineup, or replaces the one already set, and prints it. |

The flow is `my_lineups` → `lineup_options` → `check_lineup` → the user agrees → `set_lineup`. The server says so in its
`instructions`.

No tool returns or changes a rival's lineup, admins included: before the deadline the site hides them too.

## Setting a lineup

- **Leagues.** Mantra leagues only, and only while the tour is in `set_lineup`, as on the site. In a fanta league the
  players are picked from all the clubs of the tour under other limits, so `lineup_options`, `check_lineup` and
  `set_lineup` answer that the lineup is set on the site.
- **Permission.** Off by default. The manager turns it on in the profile, section "Claude"
  (`user_profiles.mcp_write_enabled`), on top of the access an admin opens. Tokens issued before the switch existed were
  issued for reading, so they do not get writing by themselves, and an admin closing access clears the switch. While
  it is off, `set_lineup` says where to turn it on and the other tools work.
- **Why a code.** `check_lineup` saves nothing and returns a digest of the lineup and of when it was last changed.
  `set_lineup` saves only a lineup that still gives that digest, so what is written is what the manager saw. It does not
  match if the arguments differ, or the lineup was changed on the site or by an earlier call with the same code.
- **Why the tour row is locked.** `Lineups::Saver` takes `FOR UPDATE` on the tour and only then reads and checks
  everything again, with the query cache off. Without it the tour could be closed between the check and the write, or two
  calls with one code could both pass.
- **Injuries and suspensions are not in the data.** The tools say so, and Claude has to look up current team news or
  tell the user to check it.
- Every save writes one log line with ids only: `[mcp] lineup saved user=1 team=5 tour=9 lineup=77`.

## Access

Closed by default. An admin opens it per manager on `manage/users/:id` ("Claude (MCP)"), which sets
`user_profiles.mcp_enabled`; the manager cannot change it. While it is off the profile has no "Connect Claude" section,
no token is issued, and `/mcp` answers 403 even to a valid token. Closing access also deletes the token and clears
`mcp_write_enabled` (`UserProfile#close_mcp_connection`), so a leaked token dies the moment an admin closes
access rather than waiting for the manager to revoke it, and reopening access cannot silently restore the right
to write without fresh consent. The manager has to connect anew.

## Connect

Profile → "Connect Claude" creates a token and shows, once, a ready command for Claude Code plus the address and the token
on their own for other Claude apps. The same section replaces or revokes the token. Only the SHA-256 of the token is
stored, and there is one token per user. From a console, `rake 'mcp:token[email]'` does the same as the button.

The command registers the connector for the server the page was opened on. Then ask "які мої склади на наступний тур?";
`/mcp` in Claude Code shows the connection status.

Locally the answers come from `mantra_development`, so they are as fresh as the last `bin/db_pull`. A pull also restores
the `users` table from production, which wipes a token issued locally: create a new one afterwards.

claude.ai connects from Anthropic's cloud over public HTTPS on port 443, so it can reach staging and production but never
localhost. It takes a static token in a request header; OAuth is needed only to connect without copying a token.

## Why it is built this way

- **Server and transport per request, stateless.** Passenger runs several processes, and the sessions the SDK would
  otherwise keep live in the memory of one of them. For the same reason subscriptions are switched off
  (`serve_subscriptions_listen: false`): a transport that lives for one request has no stream to push to, and with the
  SDK's default the request ends in a 500.
- **Hosts.** The SDK answers 403 to any `Host` but loopback and `allowed_hosts`, which is the host in the environment's
  `routes.default_url_options`.
- **No CSRF check on `/mcp`.** There is no session and no cookie, the bearer token is the only way in.
- **`McpController#current_user` is public** because lograge reads it to put `user_id` on the log line.
- **`exception_reporter`.** The SDK turns an exception inside a tool into a JSON-RPC error, so Rollbar would not see it.
- **`Lineups::Upcoming` starts from `user.teams`** and nothing else, so a rival's lineup cannot be reached. It loads
  everything up front; `MyLineups` splits main and bench in memory, because the `main` and `subs_bench` scopes would
  query once per lineup.
- **`regenerate_mcp_token!` skips validations:** an old profile that no longer passes them still gets a token.
- **Labels are in English.** Claude reads them and answers in the language it was asked in.

## Adding a tool

Subclass `MCP::Tool` in `app/services/mcp_tools/`, add it to `McpController::TOOLS`, set a `title` and
`read_only_hint`, and answer through `McpTools::Reply`. The user is in `server_context[:user]`; scope every query through
that user. A tool that writes checks `user.mcp_write_enabled?` first.
