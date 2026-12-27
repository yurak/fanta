# MCP connector

`/mcp` lets Claude read a manager's own data. It is a stateless Streamable HTTP endpoint
(`McpController`, gem `mcp`) with one tool:

| Tool | Returns |
|------|---------|
| `my_lineups` | The user's own teams in every `set_lineup` tour of their active leagues, nearest deadline first: module, main squad with positions, bench in order, or `LINEUP NOT SET`. |

It is read-only and never returns a rival's lineup, admins included: before the deadline the site hides them too.

## Access

Closed by default. An admin opens it per manager on `manage/users/:id` ("Claude (MCP)"), which sets
`user_profiles.mcp_enabled`; the manager cannot change it. While it is off the profile has no "Connect Claude" section,
no token is issued, and `/mcp` answers 403 even to a valid token. The token itself is kept, so opening access again
brings the same connection back.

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

Subclass `MCP::Tool` in `app/services/mcp_tools/`, add it to `McpController::TOOLS`, and set a `title` and
`read_only_hint`. The user is in `server_context[:user]`; scope every query through that user.
