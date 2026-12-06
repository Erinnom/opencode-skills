# opencode-skills

OpenCode agent skills. Each skill is a `SKILL.md` file that provides the agent with reusable instructions for specific tasks.

## License

[CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/) — Attribution-NonCommercial

## Skills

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
├── git-commit/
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
