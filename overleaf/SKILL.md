---
name: overleaf
description: Operate the user's self-hosted Overleaf Community Edition instance through the overleaf MCP tools — projects (list, create, rename, clone, trash, restore, delete), files (list, read, write, folders, rename, delete), zip download. Load when the user mentions Overleaf, pastes an Overleaf project URL, asks to list, create, update, rename, or delete LaTeX projects or their .tex files, or asks to compile a project or produce a PDF from one. Do NOT load for building or modifying the overleaf MCP server itself (mcp-development skill), for authoring new PDF documents from scratch (pdf-document skill), or for general LaTeX advice without an Overleaf instance.
---

# Overleaf CE Projects and Files

## Purpose

The user runs a self-hosted Overleaf Community Edition instance, accessed through `overleaf_*` MCP tools (server source: `~/.config/opencode/mcp/overleaf/server.js`, public repo `Erinnom/opencode-mcp`). Overleaf CE exposes **no official REST API** — the server drives the instance's internal web API (session cookie + CSRF) and its real-time service for entity ids. This skill covers the data model, the write/verify discipline, cache behavior, and the compile gap — the parts the individual tool descriptions do not convey.

## Data Model

- **Project** — addressed by its 24-hex id or its **exact name** (unknown/ambiguous names produce actionable errors listing candidates). Projects can be archived or trashed. A newly created project automatically contains a default `main.tex` document.
- **Files** — addressed by path inside the project (`main.tex`, `sections/intro.tex`, `figures/logo.png`); path matching is case-insensitive. Two entity kinds: editable **documents** (text-like: `.tex`, `.bib`, `.sty`, …) and **filestore files** (binaries: images, PDFs).
- **Entity ids are invisible to the session API.** Folder/doc/file ids come from the instance's real-time service, which the server speaks to directly. Structure operations (writing to the root or into existing folders, rename, delete) need that service; **reads never do** (they use the zip export).
- **Writes are whole-file upserts** — there is no partial edit. Text-like files become editable Overleaf documents; binaries must be passed as `content_base64`.
- **Reads are zip-based** with a ~2-minute per-project cache. The server invalidates its cache on its own writes, but **edits made in the web editor do not** — pass `refresh: true` right after the user touched the project in the UI.

## Core Rules

1. **Read before overwrite.** `overleaf_write_file` replaces the whole file: read it first (`overleaf_read_file`), apply the change to the complete content, write the result back.
2. **Confirm before destructive operations.** `overleaf_delete_file` (whole subtree) and `overleaf_delete_project` (permanent) require `confirm: true` — pass it only after the user confirmed the exact target. `overleaf_trash_project` is the recoverable alternative for projects.
3. **Beware staleness.** If the file may have been edited in the web UI, use `refresh: true` on `overleaf_read_file` / `overleaf_list_files`.
4. **Binaries** (images, PDFs): pass `content_base64`, never `content`. Reading a binary returns base64, size-capped.
5. **No move tool** — move = `overleaf_rename_file` + `overleaf_write_file` + `overleaf_delete_file`, or simply write the new path (missing parent folders are created automatically, existing ones are reused).
6. **Clone before bulk edits.** `overleaf_clone_project` duplicates a project — clone first, then let the batch run loose.
7. **Credentials are env-only** (`OVERLEAF_URL`, `OVERLEAF_EMAIL`, `OVERLEAF_PASSWORD`, set in the gitignored local `~/.config/opencode/opencode.jsonc`). Never pass credentials as tool arguments, never write the instance URL or credentials into committed files, skills, or notes.
8. **Verify after writing**: `overleaf_list_files`, or read the file back.

## Workflow — Read / Edit a Document

1. Locate the project: `overleaf_list_projects` (search/filters), or the 24-hex id from a pasted Overleaf URL (`/project/<id>`).
2. `overleaf_list_files` for the tree; `overleaf_read_file` for content (text as UTF-8, binary as base64).
3. Edit the full content (locally if the change is large), then `overleaf_write_file` with the **complete** new content.
4. Verify: read back, or `overleaf_list_files` for structure changes.

## Workflow — Compile / Get a PDF

The MCP server **cannot trigger compilation** (deliberate: Overleaf's CLSI build flow is too version-fragile to wrap). Two options:

1. **User compiles in the web UI** — simplest. Tell them which file must be the main document and which compiler fits (XeLaTeX when the template uses `fontspec`/Carlito, as the branded template does).
2. **Download + compile locally**: `overleaf_download_project_zip` (gives a `dest_path`) → unzip → `latexmk -xelatex` on the main `.tex`. When the document follows the branded template, validate the output with the pdf-document skill's overlap check; when a Markdown source must render identically to its Markdown-compiled reference, use that skill's Markdown→pure-LaTeX parity workflow.

The locally compiled PDF comes from the same source the user sees in Overleaf — the Overleaf copy stays the source of truth for later edits.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Stale content in read/list after a web-UI edit | ~2-minute zip cache | `refresh: true` on the read/list call |
| Structure operation fails with a real-time/tree error | The instance's `/socket.io` endpoint unreachable from the server process | Reads still work (zip export); restart OpenCode, then retry the write |
| 403 on mutations that persist | Stale session after instance restart | The server re-logs in automatically; if it persists, restart OpenCode |
| 401 on every call | Wrong `OVERLEAF_EMAIL`/`OVERLEAF_PASSWORD` | User updates them in `~/.config/opencode/opencode.jsonc` (gitignored); restart OpenCode |
| Project name ambiguous / not found | Name mismatch or duplicate | Use the 24-hex id from the Overleaf URL |
| Upload rejected with a folder error | Tree cache stale after web-UI structure changes | `refresh: true`, retry the write |
| Login rate-limit errors | Repeated logins (server flapping) | The server logs in once per session — avoid restart loops |

## Anti-Patterns

- Writing partial content expecting a merge — `overleaf_write_file` replaces the entire file.
- Deleting with `confirm: true` without explicit user confirmation — file deletion is immediate and permanent (only Overleaf version history can undo); project deletion is permanent, trash is not.
- Trying to compile through the MCP tools — no compile tool exists by design; use the web UI or download + local compile.
- Hardcoding instance URLs, credentials, project ids, or document contents into skills, notes, or committed files.
- Asking for the Overleaf password in chat — credentials are configured once, locally, in the gitignored config.
- Treating `overleaf_trash_project` as a deletion, or `overleaf_delete_project` as recoverable.