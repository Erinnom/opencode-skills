# opencode-skills

OpenCode agent skills. Each skill is a `SKILL.md` file that provides the agent with reusable instructions for specific tasks.

## License

[CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/) — Attribution-NonCommercial

## Skills

### overleaf

Operate a self-hosted Overleaf Community Edition instance through the overleaf MCP tools — projects, files, folders, zip download.

Load when the user mentions Overleaf, pastes an Overleaf URL, or asks to edit LaTeX project files or compile a project.

### flowsint

Operate a Flowsint CTI platform through the flowsint MCP tools — investigations, sketches, typed nodes and edges, bulk imports, enrichers, scans.

Load when the user mentions Flowsint or asks to build or repair a CTI/OSINT graph.

### openproject

Operate an OpenProject instance through the openproject MCP tools — work packages, projects, statuses, comments.

Load when the user mentions OpenProject or asks to search, create, or update work packages.

### mcp-development

Design, scaffold, implement, test, and ship MCP servers and clients following the current specification.

Load when writing, debugging, or publishing an MCP server or client.

### pdf-document

Generate professional PDF documents from Markdown or LaTeX using a branded template.

Load when asked to create, write, or convert a document to PDF.

### write-skill

Write, review, or improve OpenCode agent skills (`SKILL.md` files).

Load when creating a new skill, editing an existing one, or optimizing a skill's description or structure.

### sensitive-info-check

Scan files, commits, and diffs for sensitive information before pushing to GitHub or publishing online.

Load when preparing to push, create a PR, export artifacts, write documentation, or share code/screenshots.

### pdf-read

Extract and analyze text from PDF files using the pdftotext command.

Load when asked to read, summarize, or search the content of a PDF.

### git-commit

Commit verified changes in git repositories and gate pushes behind a sensitive-information check.

Load when finishing file edits in a repo, or when asked to commit or push.

## Directory Layout

```
skills/
├── flowsint/
│   └── SKILL.md
├── git-commit/
│   └── SKILL.md
├── mcp-development/
│   └── SKILL.md
├── openproject/
│   └── SKILL.md
├── overleaf/
│   └── SKILL.md
├── pdf-document/
│   └── SKILL.md
├── pdf-read/
│   └── SKILL.md
├── sensitive-info-check/
│   ├── SKILL.md
│   └── scripts/
│       └── check-sensitive.sh
└── write-skill/
    └── SKILL.md
```

## How Skills Work

OpenCode discovers skills from `~/.config/opencode/skills/` and loads them via the `skill` tool. Each skill is loaded by its `name` in the YAML frontmatter.
