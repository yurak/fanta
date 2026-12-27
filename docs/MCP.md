# MCP connector

`/mcp` lets Claude read a manager's own data. It is a stateless Streamable HTTP endpoint
(`McpController`, gem `mcp`) with one tool:

| Tool | Returns |
|------|---------|
| `my_lineups` | The user's own teams in every `set_lineup` tour of their active leagues, nearest deadline first: module, main squad with positions, bench in order, or `LINEUP NOT SET`. |

It is read-only and never returns a rival's lineup, admins included: before the deadline the site hides them too.

## Connect locally

1. `bin/rails db:migrate`, then start the app.
2. Issue a token. It is shown once, only its SHA-256 is stored, and a new one replaces the old:
   `bin/rails 'mcp:token[you@example.com]'`
3. Register it in Claude Code (`--scope user` makes it available in every folder). 3333 is the port of `Procfile.dev`:

   ```
   claude mcp add --scope user --transport http fanta http://localhost:3333/mcp --header "Authorization: Bearer <token>"
   ```

4. Ask "які мої склади на наступний тур?". `/mcp` in Claude Code shows the connection status.

The answers come from `mantra_development`, so they are as fresh as the last `bin/db_pull`. A pull also restores the
`users` table from production, which wipes a token issued locally: issue a new one afterwards.

## Why it is built this way

- **Server and transport per request, stateless.** Passenger runs several processes, and the sessions the SDK would
  otherwise keep live in the memory of one of them. For the same reason subscriptions are switched off
  (`serve_subscriptions_listen: false`): a transport that lives for one request has no stream to push to, and with the
  SDK's default the request ends in a 500.
- **No CSRF check.** There is no session and no cookie, the bearer token is the only way in.
- **`McpController#current_user` is public** because lograge reads it to put `user_id` on the log line.
- **`exception_reporter`.** The SDK turns an exception inside a tool into a JSON-RPC error, so Rollbar would not see it.
- **`Lineups::Upcoming` starts from `user.teams`** and nothing else, so a rival's lineup cannot be reached. It loads
  everything up front; `MyLineups` splits main and bench in memory, because the `main` and `subs_bench` scopes would
  query once per lineup.
- **`regenerate_mcp_token!` skips validations:** an old profile that no longer passes them still gets a token.
- **Labels are in English.** Claude reads them and answers in the language it was asked in.

## Not done yet: production and claude.ai

- The SDK accepts only loopback `Host` headers and answers 403 to the rest. Pass
  `allowed_hosts: ['mantrafootball.org']` to the transport in `McpController`.
- Deploy with the migration and issue the token on the server.
- claude.ai connects from Anthropic's cloud, over public HTTPS on port 443. It takes a static token in a request
  header; OAuth is needed only if other managers should connect without a token issued by hand.

## Adding a tool

Subclass `MCP::Tool` in `app/services/mcp_tools/`, add it to `McpController::TOOLS`, and set a `title` and
`read_only_hint`. The user is in `server_context[:user]`; scope every query through that user.
