---
name: mcp-development
description: Designs, scaffolds, implements, tests, and ships Model Context Protocol (MCP) servers and clients following the current specification (2026-07-28: stateless, server/discover, Streamable HTTP) and official SDKs. Load when the user asks to write, create, code, or scaffold an MCP server or client, design MCP tools, resources, or prompts, choose a transport or auth approach for MCP, debug an MCP server that will not connect or whose tools fail, or publish an MCP server to the MCP Registry. Do NOT load for general REST/HTTP API design, or for pure usage questions about an existing third-party MCP server with no coding involved.
last_verified: 2026-12-06
---

# MCP Development

## Purpose

Build MCP servers (and occasionally clients) that are correct against the current protocol revision, follow official SDK patterns, design tools that language models actually use well, and pass security and testing gates before shipping. The state of the art as of late 2026 is the **2026-07-28 specification**: MCP is now **stateless**, discovery happens via `server/discover`, and remote servers are plain HTTP workloads. Older tutorials (2025 era) describe an `initialize` handshake and session IDs that no longer exist in new code.

## Protocol Snapshot (2026-07-28)

Know these before writing code; they change almost everything vs. 2025-era MCP:

- **Transport**: JSON-RPC 2.0. Local servers: stdio. Remote servers: Streamable HTTP (a normal HTTP workload; the old HTTP+SSE transport is deprecated).
- **Stateless**: no `initialize`/`notifications/initialized` handshake, no `Mcp-Session-Id`, no sessions. Every request carries its protocol version and client capabilities in `_meta` (`io.modelcontextprotocol/protocolVersion`, `io.modelcontextprotocol/clientCapabilities`; clients SHOULD add `io.modelcontextprotocol/clientInfo`). Servers identify themselves in each result's `_meta` (`io.modelcontextprotocol/serverInfo`). Version mismatch → `UnsupportedProtocolVersionError` (-32022).
- **`server/discover`**: servers MUST implement it; advertises supported protocol versions, capabilities, and identity. Clients probe with it (also used as a backward-compat probe on stdio).
- **`resultType`**: every result carries `resultType: "complete"` or `"input_required"`.
- **Multi Round-Trip Requests (MRTR)**: instead of server-initiated requests, a server returns an `InputRequiredResult` with `inputRequests`; the client retries the original request (new JSON-RPC id) with `inputResponses` and `requestState`.
- **State across calls**: no implicit per-connection state. Return an explicit, server-minted handle from a creation tool and accept it as an ordinary argument later (see Stateful Tools below).
- **Notifications**: `subscriptions/listen` is the single long-lived POST-response stream for list-change and resource-subscription notifications. `ping`, `logging/setLevel`, and `notifications/roots/list_changed` are removed; log level is per-request via `_meta` `io.modelcontextprotocol/logLevel`.
- **Deprecated (do not adopt in new code)**: Roots, Sampling, Logging features; HTTP+SSE transport; OAuth Dynamic Client Registration (use Client ID Metadata Documents).
- **Extensions** (opt-in, capability-negotiated): Tasks (async long-running work), Skills, MCP Apps (inline UI), Events.
- **Caching**: list/read results (`tools/list`, `resources/list`, `resources/read`, `server/discover`, ...) carry required `ttlMs` and `cacheScope` ("public" | "private"). Return `tools/list` in a **stable order** — identical across requests when the tool set is unchanged (enables client caching and LLM prompt-cache hits).

## Workflow

1. **Discovery** — answer (ask the user only for what you cannot infer):
   - What does it connect to? (cloud API, local process, filesystem, hardware)
   - Who runs it? (just you, a team, public installers)
   - Action surface? (a handful of operations vs. wrapping a large API)
   - Interaction needs? (plain text, structured input via elicitation, rich UI widgets)
   - Upstream auth? (API key, OAuth 2.0, none)
2. **Pick a deployment path**:
   - **Remote Streamable HTTP** — default for anything wrapping a cloud API. Zero install friction, one deployment serves all users, OAuth redirects work properly.
   - **Local stdio** — prototyping and single-machine tools; upgrade path is MCPB.
   - **MCPB bundle** — package a local server *with its runtime* as a `.mcpb` archive so users need no Node/Python (github.com/modelcontextprotocol/mcpb).
   - **MCP Apps** — add interactive widgets (pickers, charts, forms) rendered in chat when elicitation's flat form is too limited.
3. **Scaffold with an official SDK** (below). Do not hand-roll JSON-RPC unless there is no SDK for the language.
4. **Implement tools** following the Tool Design rules below.
5. **Test with MCP Inspector** against both protocol eras, then wire into a real client.
6. **Security review** against the checklist.
7. **Ship**: connect to clients, optionally publish to the MCP Registry (registry.modelcontextprotocol.io) or wrap as MCPB.

## SDK Scaffolds

Official SDKs live under github.com/modelcontextprotocol (tiers defined by SEP-1730). The two most common, current as of the 2026-07-28 docs:

### Python (SDK ≥ 2.0.0, Python ≥ 3.10)

```bash
uv init weather && cd weather
uv venv && source .venv/bin/activate
uv add "mcp[cli]"
```

```python
from mcp.server import MCPServer
from mcp.server.mcpserver.exceptions import ToolError

mcp = MCPServer("weather")

@mcp.tool()
async def get_alerts(state: str) -> str:
    """Get weather alerts for a US state.

    Args:
        state: Two-letter US state code (e.g. CA, NY)
    """
    # Type hints + docstrings auto-generate the tool's inputSchema.
    ...
    raise ToolError("Unable to fetch alerts.")  # tool execution error

if __name__ == "__main__":
    mcp.run(transport="stdio")
```

### TypeScript (Node ≥ 20)

```bash
npm install @modelcontextprotocol/server zod
npm install -D @types/node typescript
```

```typescript
import { McpServer } from "@modelcontextprotocol/server";
import { serveStdio } from "@modelcontextprotocol/server/stdio";
import { z } from "zod";

// serveStdio calls this factory whenever it needs an instance
// (including once for a server/discover probe), so return a fresh server each call.
function createServer() {
  const server = new McpServer({ name: "weather", version: "1.0.0" });

  server.registerTool(
    "get_alerts",
    {
      description: "Get weather alerts for a state",
      inputSchema: z.object({
        state: z.string().length(2).describe("Two-letter state code (e.g. CA, NY)"),
      }),
    },
    async ({ state }) => {
      // return { content: [{ type: "text", text: "..." }], isError: true } for failures
    },
  );

  return server;
}

serveStdio(createServer, { onerror: (e) => console.error("Weather MCP error:", e) });
```

Set `"type": "module"` in package.json, build with `tsc` before running, and remember: `serveStdio` negotiates the protocol revision per client, so the server serves both 2026-07-28 and 2025-era clients. Hand-wiring `server.connect(new StdioServerTransport())` only serves 2025-era clients — avoid it.

### Other official SDKs

| Language | Package | Notes |
|---|---|---|
| Java | `org.springframework.ai:spring-ai-starter-mcp-server` | `@Tool` / `@ToolParam` annotations; Spring Boot auto-config; currently 2025-11-25 era |
| Kotlin | `io.modelcontextprotocol:kotlin-sdk` | `Server` + `StdioServerTransport`; 2025-11-25 era |
| C# | NuGet `ModelContextProtocol` + `Microsoft.Extensions.Hosting` | `[McpServerToolType]`/`[McpServerTool]`; `AddMcpServer().WithStdioServerTransport().WithToolsFromAssembly()`; use `CreateEmptyApplicationBuilder` (not `CreateDefaultBuilder`) for stdio |
| Others | github.com/modelcontextprotocol | Swift, Rust, Go, Dart, Ruby, PHP SDKs exist; check the SDKs docs page for tier |

## Tool Design Rules

- **Names**: 1–128 chars, only `[A-Za-z0-9_.-]`, case-sensitive, unique within the server. No spaces or special chars. Clients aggregating multiple servers may prefix names, so avoid generic collisions where reasonable.
- **One operation per tool.** Small, focused servers over one giant API wrapper. Ship read-only tools first; add writes after learning usage.
- **Descriptions are prompts.** Write them for the model: what it does, when to use it, what the parameters mean, what comes back. Include format constraints ("YYYY-MM-DD", "two-letter code").
- **Schemas**: JSON Schema 2020-12 by default. Constrain with enums, min/max, lengths. For no-parameter tools use `{"type": "object", "additionalProperties": false}` (never `null`).
- **outputSchema + structuredContent**: when the result is data, declare an `outputSchema` and return `structuredContent`; also include the serialized JSON as a text block for backwards compatibility.
- **Stable ordering** of `tools/list` results — identical across requests when the set is unchanged.
- **Annotations/descriptions are untrusted input** to clients unless the server is trusted — never encode instructions in them meant to override client policy.
- **Stateful tools**: MCP has no session. For multi-step state (cart, browser context, transaction), return an opaque handle (`bsk_a1b2c3`) from a creation tool, accept it as an argument later. Keep handles opaque and unguessable (UUIDv4 entropy if unauthenticated), bound their lifetime, state the retention policy in the creation tool's description, verify authorization on every call, and return a clear tool error on expiry so the model can recreate.

## Error Handling

Two distinct channels — use the right one:

1. **Protocol errors** (JSON-RPC `error`): request-structure problems the model can't fix — unknown tool, malformed request, server failure. Example: `-32602` Invalid params (also used for resource-not-found since 2026-07-28).
2. **Tool execution errors** (`isError: true` in the result): API failures, input constraint errors, business-logic errors. Return **actionable** messages the model can self-correct from: *"Departure date must be in the future; today is 2025-08-08."* Not *"Error 500"*.

Never throw raw stack traces or leak internals into tool results.

## Logging Rules

- **stdio servers: NEVER write to stdout** — it corrupts JSON-RPC framing and breaks the server. No `print()` (Python), no `console.log()` (TS), no `System.out` (Java), no `println()` (Kotlin), no `Console.Write` (C#).
- Log to **stderr** instead: Python `logging.getLogger(__name__)`, TS `console.error()`, or a file/OpenTelemetry pipeline.
- HTTP servers may log to stdout freely.
- The MCP `Logging` feature is deprecated; prefer stderr (stdio) or OpenTelemetry. If you emit `notifications/message`, only for requests that asked via `_meta` logLevel.

## Security Checklist

Servers MUST:

- [ ] Verify all tool inputs against the schema before acting.
- [ ] Enforce access control per request; rate-limit invocations; sanitize outputs.
- [ ] Keep least privilege: the server's credentials reach only what its tools need.
- [ ] Never put secrets, tokens, or PII into `x-mcp-header` parameters (they become visible HTTP headers) or into logs.

Deployment hardening (2026 published federal cybersecurity advisories):

- [ ] Run untrusted or third-party servers in isolated containers with minimal permissions and egress control.
- [ ] Prefer per-request identity (OAuth 2.1 / OIDC) over shared pasted API keys; verify the `iss` parameter on auth responses; key persisted credentials by issuer.
- [ ] Treat tool output and descriptions as untrusted content — prompt-injection surface. Don't let fetched web/content data steer subsequent tool calls without user consent.
- [ ] Audit-log tool invocations (who, what, when, result).
- [ ] For local servers: consent before executing; scan for unauthenticated/open MCP endpoints on the network.

## Authorization (remote servers)

- OAuth 2.1 with PKCE; the MCP server acts as a **resource server** and publishes protected resource metadata naming its authorization server.
- Client registration: prefer **Client ID Metadata Documents** (client serves its metadata at a URL); DCR remains for legacy auth servers.
- Machine-to-machine: OAuth client credentials extension exists for headless flows.
- Do not invent custom token schemes when the spec flows fit.

## Testing and Debugging

**MCP Inspector** is the official tool (web UI, CLI, TUI, `mcpdo` for persistent connections, plus load testing):

```bash
# Interactive web UI
npx @modelcontextprotocol/inspector

# CLI: note the Inspector defaults to the LEGACY era — test BOTH eras
npx @modelcontextprotocol/inspector --cli node build/index.js --protocol-era modern --method tools/list
npx @modelcontextprotocol/inspector --cli node build/index.js --protocol-era legacy --method tools/list
```

- `--protocol-era modern` exercises the 2026-07-28 stateless flow; `legacy` the 2025 `initialize` handshake. A healthy server answers both.
- Load-test tool mixes from the web client or CLI to read latency/error-rate summaries.

**Connect to a real client**:

- OpenCode (`opencode.jsonc`; servers under `mcp.servers`, not directly under `mcp`):

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "mcp": {
    "servers": {
      "weather": {
        "type": "local",
        "command": ["uv", "--directory", "/ABS/PATH/weather", "run", "weather.py"],
        "environment": { "API_KEY": "{env:API_KEY}" }
      }
    }
  }
}
```

  `protocol` accepts `auto` (probe `server/discover`, fall back to legacy), `legacy`, or `2026-07-28`. CLI: `opencode mcp add`, `opencode mcp list`, `/mcps` in-session.
- Claude Desktop (`claude_desktop_config.json`): absolute paths only; restart the app after editing.

**Common failure → cause**:

| Symptom | Cause | Fix |
|---|---|---|
| Client shows server as failed/instant exit | stdio server wrote to stdout | Move all logging to stderr |
| Tools never appear | TS not built, or wrong path in config | `npm run build`; use absolute paths |
| Works in Inspector, not in client | Client uses old protocol era, or server only serves 2026-07-28 | Test both eras; use SDK's serve helper that negotiates |
| Tool calls hang | Long operation without Tasks extension | Move to `io.modelcontextprotocol/tasks` extension |
| `UnsupportedProtocolVersion` (-32022) | Client/server version skew | Implement `server/discover`; upgrade SDK |

## Shipping

- **MCP Registry** (registry.modelcontextprotocol.io): official discovery catalog; quickstart + GitHub Actions publishing docs exist; verify provenance and follow moderation policy.
- **MCPB**: bundle a local stdio server with its runtime for users without language toolchains.
- **Remote deploy**: Cloudflare Workers or portable Express/FastMCP are the reference patterns for Streamable HTTP servers.
- Anthropic also publishes an official `mcp-server-dev` agent-skill plugin (build-mcp-server / build-mcp-app / build-mcpb) in `anthropics/claude-plugins-official` — a valid alternative scaffold source, but this skill is sufficient on its own.

## Anti-Patterns

- Coding against 2025-era tutorials: `initialize` handshake, `Mcp-Session-Id`, SSE GET streams, `resources/subscribe`, `ping`, `logging/setLevel`, server-initiated `sampling`/`roots`/`elicitation` requests — all gone or deprecated in new code.
- Writing to stdout from a stdio server.
- Hand-rolling JSON-RPC when an official SDK exists.
- One mega-tool wrapping a whole API instead of a few focused tools; or 50 tools where 5 would do (tool-list bloat hurts model selection and prompt caching).
- Returning opaque failures ("Error", "failed") instead of actionable `isError` messages.
- Relying on implicit connection state between tool calls.
- Skipping `outputSchema`/`structuredContent` for data-returning tools.
- Hardcoded secrets in code, config, or tool parameters; shared credentials across users.
- Testing only one protocol era before shipping.
- Trusting tool descriptions/annotations from untrusted third-party servers.

## Pre-Ship Checklist

- [ ] `server/discover` implemented; both protocol eras tested with Inspector CLI.
- [ ] All tools: conforming names, described for models, constrained schemas, stable ordering.
- [ ] Data tools return `structuredContent` + `outputSchema` + serialized-text fallback.
- [ ] Failures return actionable `isError: true` results; no stack traces leak.
- [ ] stdio logs go to stderr only; verified by running the server bare.
- [ ] Inputs verified against schema, authz enforced per request, secrets out of params/logs/headers.
- [ ] State (if any) via explicit opaque handles with expiry + clear expiry errors.
- [ ] Wired into at least one real client (OpenCode, Claude Desktop, or similar) successfully.