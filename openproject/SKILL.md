---
name: openproject
description: Operate the user's OpenProject instance through the openproject MCP tools — work packages (search, create, update, comment), projects, and reference data (statuses, types, priorities, users). Load when the user mentions OpenProject, asks to search, create, update, or comment on work packages or tasks/tickets, change statuses or assignees, review project state, or asks for a PM status report from their instance. Do NOT load for building or modifying the openproject MCP server itself (mcp-development skill), for Flowsint CTI graphs (flowsint skill), or for general project-management advice without an OpenProject instance.
---

# OpenProject Work Packages

## Purpose

The user runs an OpenProject instance (project management, API v3) accessed through `openproject_*` MCP tools. This skill covers the data model, the read-before-write discipline that optimistic locking requires, and instance-specific discovery — the parts the individual tool descriptions do not convey.

## Data Model

- **Project** → contains **work packages** (the unit of work: task, bug, feature…). A work package has: `subject`, `type`, `status`, `assignee`, `responsible`, `priority`, `startDate`/`dueDate`, `doneRatio` (0–100), `description`, `lockVersion`, and **comments**.
- **Statuses and types are instance-defined.** Every OpenProject install customizes its workflow (statuses like *New → In progress → Developed → Closed* vary widely) and its work package types. Never assume the default set.
- Reference data — statuses, types, priorities, users — is addressed by **numeric id** in the API but the MCP tools accept **names too** (case-insensitive, resolved server-side with a 5-minute cache).
- List tools return **summaries** (id, subject, status, type, project, assignee, priority, dates, lockVersion). The description text is only in `openproject_get_work_package`.
- Updates are **PATCH semantics**: only provided fields change; the response carries the new `lockVersion`.

## Core Rules

1. **Discover, don't guess.** Before writing, confirm valid values with `openproject_list_statuses`, `openproject_list_types`, `openproject_list_priorities`, `openproject_list_users`. Status names are the most common gotcha — each instance renames them.
2. **Read before write.** `openproject_get_work_package` first: it gives the current values and the `lockVersion`. `openproject_update_work_package` refetches the lockVersion when omitted, but a concurrent edit between fetch and PATCH still conflicts — on a lock error, re-read and retry once.
3. **Dates are `YYYY-MM-DD`.** The tools reject anything else.
4. **Ambiguity errors are actionable.** If a name resolves to several users/statuses, the error lists candidates with ids — pick the id and retry.
5. **Paginate on purpose.** List tools default to 50 (max 100) and report `total`; when `count < total`, raise `limit` or walk `offset` before concluding "there are none".
6. **Confirm before bulk writes.** Single create/update/comment is fine; changing status or assignee on many work packages at once — summarize the plan and get user confirmation first. There is no delete tool by design; deletion happens in the web UI.
7. **Credentials never travel as tool arguments.** Auth is env-only (`OPENPROJECT_API_KEY`); never ask for or echo keys in chat beyond what the user volunteers for config setup.

## Workflow — Search / Triage

1. Scope it: `project` (id or identifier slug), or leave empty for all visible work packages.
2. Filter: `query` (free text **or** work package id), `state` (`open`/`closed`), `status`, `assigned_to`, `priority`, `type`, `updated_since`.
3. Sort with `sort` (default `updated_desc`). Report results as a compact table: id, subject, status, assignee, due date.
4. For the full record of one item (description, author), `openproject_get_work_package`.

## Workflow — Create

1. Find the target project: `openproject_list_projects` (or the identifier from a URL the user pastes — the slug after `/projects/`).
2. If the type matters, check `openproject_list_types`; a type not configured in the project makes creation fail with a validation error — pick another type or ask.
3. `openproject_create_work_package` with project, subject, and optionally type/status/assignee/priority/dates/description.
4. Report the new work package id and subject back to the user.

## Workflow — Update / Comment

1. Locate: `openproject_list_work_packages` (query by subject text or id).
2. Read: `openproject_get_work_package` — confirm you have the right item and see current values.
3. Write: `openproject_update_work_package` (only the fields to change) or `openproject_add_comment` for discussion.
4. Verify: the update response returns the new state and lockVersion; for multi-field changes, re-read if anything looks off.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| 401 on every call | `OPENPROJECT_API_KEY` missing, revoked, or regenerated | User regenerates the key under *My account → Access tokens → API* in OpenProject; put it in `OPENPROJECT_API_KEY` in the local opencode config (`~/.config/opencode/opencode.jsonc`, gitignored); restart OpenCode if the change doesn't take effect |
| 403 on a project | The API user lacks a membership/role in that project | Permissions are per-project in OpenProject; the user must grant access in the project's members settings — the connector cannot work around it |
| 404 on project/work package | Wrong id, or identifier typo (identifiers are URL slugs) | `openproject_list_projects` / `openproject_list_work_packages` to find the real id |
| Lock conflict on update | Work package changed since it was read | Re-read with `openproject_get_work_package`, re-apply the change, retry |
| "Ambiguous …" error | Several users/statuses share the name | Use the numeric id from the error's candidate list or from the corresponding `list` tool |
| Filter returns 0 results but items exist | Status/type/priority name doesn't match the instance's workflow, or pagination cut it off | Check names with the `list_*` tools; compare `count` vs `total`; prefer `state: "open"` over a specific status when in doubt |
| Validation error on create | Missing required field for the project's form (e.g. type), or date outside allowed range | Read the error message — OpenProject validation errors are explicit — and adjust |

## Anti-Patterns

- Guessing status, type, priority, or user names instead of listing them.
- Updating without reading first, or retrying a lock conflict with a stale lockVersion.
- Treating list summaries as complete records (no description) when the user asks "what does it say".
- Bulk status/assignee changes without user confirmation.
- Hardcoding instance URLs, API keys, project names, or work package contents into skills, notes, or committed files.
- Passing credentials as tool arguments or asking for passwords in chat.