---
name: flowsint
description: Operate the user's Flowsint CTI platform through the flowsint MCP tools — investigations, sketches (graphs), typed nodes and edges, bulk imports, the type registry, enrichers, scans, and AI chat. Load when the user mentions Flowsint, pastes a Flowsint investigation or graph URL, asks to add, edit, retype, or delete nodes or edges in an investigation, build or repair a CTI/OSINT graph, run enrichers or scans, or use Flowsint chats. Do NOT load for general threat-intel web research without a Flowsint instance, or for standalone Shodan queries.
---

# Flowsint CTI Graphs

## Purpose

The user runs a Flowsint instance (graph-based CTI/OSINT investigation platform) accessed through `flowsint_*` MCP tools. This skill covers the data model, the invariants that keep graphs loadable, the write/verify workflow, and recovery — the parts the individual tool descriptions do not convey.

## Data Model

- **Investigation** → contains **sketches**; a **sketch** is one graph of typed **nodes** + labeled **edges**.
- URL shape: `/dashboard/investigations/{investigation_id}/graph/{sketch_id}` — first UUID = investigation, second = sketch.
- Node type lives in the `nodeType` property and is stored **lowercase** (`domain`, `ip`, `username`, `phrase`); input matching is case-insensitive (`IP` resolves to registry type `Ip`, stored as `ip`).
- Each type has a **primary field** (Domain→`domain`, Ip→`address`, Username→`value`, Phrase→`text`, Email→`email`, …) and optional required fields — always confirm with `flowsint_list_types`.
- Edges connect nodes by Neo4j element ID; edge labels are free-form (e.g. `resolves-to`, `sert [F]`).

## Core Rules

1. **Types must exist in the registry.** Call `flowsint_list_types` before writing nodes. An unknown or custom type makes the WHOLE sketch graph return HTTP 500 — nothing loads. Never invent types; `flowsint_list_custom_types` should normally be empty.
2. **Field values are validated server-side.** A value that does not fit its type (e.g. `Ip.address = "not-an-ip"`, a malformed email) breaks the whole graph, not just that node. `flowsint_update_node` detects this and auto-rolls-back; `flowsint_add_node` and `flowsint_import_bulk` do NOT — so always run `flowsint_graph_health` after writes.
3. **Verify after every write session**: `flowsint_graph_health` must report `healthy: true` (status 200, no `nonNativeTypes`).
4. **CTI entity mapping**: IP→`Ip`, domain→`Domain`, URL→`Website`, email→`Email`, organization→`Organization`, malware sample→`Malware`; everything else (CVE IDs, TTP IDs, tool names, file hashes, free text)→`Phrase`. Legacy aliases are handled automatically (`ip`, `url`, `text`, `hash`, `cve`, `ttp`, `tool`).
5. **Never delete a sketch to fix a graph** — `flowsint_delete_sketch` wipes the entire graph. Delete the offending node instead.
6. **Edit, don't recreate**: use `flowsint_update_node` for type/label/field/note/position changes. Recreating a node loses its element ID, position, and edges.

## Workflow — Build or Update a Graph

1. **Locate the target**: `flowsint_list_investigations` and `flowsint_list_sketches`, or parse the IDs from the URL the user pastes.
2. **Inspect**: `flowsint_list_sketch_nodes` (id/label/type) or `flowsint_get_graph` (full `nds`/`rls`). Element IDs and labels come from here — never guess them.
3. **Check types**: `flowsint_list_types` → primary field and required fields of the type you plan to use.
4. **Write**:
   - Batch: `flowsint_import_bulk` (idempotent — skips existing labels/edges; auto grid layout).
   - Single node: `flowsint_add_node`; edges: `flowsint_add_edge` (source/target resolved by label).
   - Changes: `flowsint_update_node` (identify by `node_id` or current `label`; only provided arguments change).
5. **Verify**: `flowsint_graph_health`. If a new node broke the graph: delete it with `flowsint_delete_node` using its element ID — deletion by `node_id` works even when the graph endpoint returns 500 (label resolution does not).

## Beyond Graphs

- **Enrichers**: `flowsint_list_enrichers`, `flowsint_test_enricher`, `flowsint_generate_enricher` (AI template generation).
- **Flows** (automated investigation sequences): `flowsint_list_flows`, `flowsint_create_flow`, `flowsint_get_flow_raw_materials`.
- **Analyses**: `flowsint_list_analyses`, `flowsint_create_analysis`. **Scans**: `flowsint_run_scan`. **Type detection**: `flowsint_detect_type`.
- **AI chat**: `flowsint_list_chats`, `flowsint_create_chat`, `flowsint_send_chat_message`.
- **Auth/keys**: the MCP server authenticates with `FLOWSINT_TOKEN` — a JWT from Flowsint username/password login. There is **no API-key auth** for the API (`/api/keys` vault entries are third-party enricher credentials, managed via `flowsint_create_vault_key`/`flowsint_list_vault_keys`). On 401 (expired token), run `~/.config/opencode/mcp/flowsint/renew-token.sh` via the shell tool: without a TTY it opens a desktop terminal window where the user types credentials with hidden input. Tell the user the window is open, wait for their confirmation, then verify with a live call (e.g. `flowsint_get_current_user`). Credentials never pass through the model; never ask for passwords in chat.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Graph endpoint 500 / "Graph not loadable" | Non-native type or invalid field value somewhere in the sketch | Delete the offending node by element ID (`flowsint_delete_node` works on a broken graph); if the ID is unknown, the sketch needs DB-level repair or a rebuild |
| 401 on every call | `FLOWSINT_TOKEN` JWT expired or invalid | Run `flowsint/renew-token.sh` via the shell tool — it opens a desktop terminal window for the user's credentials; config change hot-reloads the MCP server |
| 422 on node add | Hand-crafted payload missing the required `id` field | Use the MCP tools instead of raw API calls |
| Health lists lowercase types as `nonNativeTypes` | Stale MCP server process (old build compared types case-sensitively) | The server source is `~/.config/opencode/mcp/flowsint/server.js`; restart OpenCode to reload it after changes |
| "Type X requires field(s): …" | Missing required fields for the type | Pass them via `fields` (or `value` for the primary field) |
| Node shows a generic icon/color | `nodeType` not lowercase; a stored `nodeColor` also overrides type-based coloring | `flowsint_update_node` with `new_type` |

## Anti-Patterns

- Inventing node types or using custom types.
- Bulk writes without a follow-up `flowsint_graph_health`.
- Values that do not match the type's semantics (non-IP in `Ip.address`, non-email in `Email.address`).
- Deleting/recreating nodes or sketches to edit them.
- Guessing element IDs or labels instead of listing them first.
- Hardcoding instance URLs, tokens, or investigation contents into skills, notes, or committed files.
