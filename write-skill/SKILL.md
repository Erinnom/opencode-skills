---
name: write-skill
description: Write, review, or improve OpenCode agent skills (SKILL.md files). Use when creating a new skill, editing an existing one, or optimizing the skill's description or structure. Load when the user mentions "skill", "SKILL.md", or asks to write a new capability for the agent. Do NOT load for general documentation writing, technical writing, or when no SKILL.md file or agent capability is involved.
license: CC-BY-NC-4.0
---

# Writing OpenCode Skills

## Scope

Create, edit, and optimize OpenCode agent skills — `SKILL.md` files and their supporting directories. A skill gives the agent reusable instructions for a specific task. The skill is discovered by its `description` and loaded by its ID via the `skill` tool.

## Loading Model — The Core Mechanic

Two facts about how skills reach the model drive every writing decision:

1. **The description is always in context.** The model sees every skill's description at all times and selects skills using descriptions alone. The body is invisible until after selection. The description carries the entire load decision.

2. **The body loads once, in full, on selection.** There is no second fetch the model can be relied on to make. Whatever the skill needs to say must be inside `SKILL.md`. Everything the skill references must either be in `SKILL.md` or in supporting files co-located beside it.

### Consequences

- Write the description so the load decision can be made from it alone.
- Write the body self-contained: assume the reader has this file and its description, nothing else.
- Never reference content outside the skill as if it were always present ("as covered in the X skill").
- Keep all content in `SKILL.md`. Do not split material into companion files (`advanced.md`, `details.md`) that require an additional load the model may not perform.

## File Contract

```
skills/<skill-name>/SKILL.md
```

| Rule | Requirement |
|------|-------------|
| Filename | Exactly `SKILL.md` (case-sensitive) |
| Directory name | Lowercase kebab-case, must match `name:` in frontmatter |
| Frontmatter | `name` (required), `description` (required) |
| Name | 1–64 characters, lowercase letters, numbers, hyphens only |
| Description | ≤ 1024 characters, no XML angle brackets |

### Frontmatter

```yaml
---
name: skill-name
description: What the skill does and when to use it.
---
```

Optional fields: `last_verified` (ISO date `'YYYY-MM-DD'`), `metadata.opencode/autoinvoke: false`.

### Naming Conventions

Prefer descriptive compound names: `language-typescript`, `workflow-git-cli`, `pdf-document`.

Avoid: vague names (`helper`, `utils`), single words when a compound is clearer.

## Section Order

Follow this structure. Not every section is required; scale to content:

1. **Purpose** — What the skill does, when it applies
2. **Core Rules / Principles** — The non-negotiable constraints
3. **Detailed Sections** — Domain-specific guidance, patterns, examples, workflows
4. **Anti-Patterns** — What to avoid (flat bullet list)
5. **Checklist** — Final summary of do/don't rules (optional)

## Writing the Description

The description is the primary trigger. The model chooses from all available skills using descriptions alone.

### Rules

- Write in **third person**: "Processes Excel files and generates reports" — not "I help with" or "Use this to".
- Lead with **what it does**, then **when to use it** with concrete trigger phrases.
- Include **specific trigger situations** the user would actually type. Distinct triggers earn their place; synonyms do not.
- For request-cued skills (triggered by varied phrasings), enumerate the genuinely distinct situations.
- An imperative load cue may follow: "Load before reviewing a pull request."

### Good vs Bad

| Bad | Good |
|-----|------|
| `Helps with documents` | `Generate professional PDF documents from Markdown or LaTeX using a branded template. Load when the user asks to create, write, or convert a document to PDF.` |
| `Processes data` | `Analyze CSV, Excel, and JSON files, compute statistics, and produce summary reports with charts.` |
| `I can help you write code` | `Write, review, and refactor TypeScript code following the project conventions defined in `tsconfig.json` and `eslint.config.js`. Load when editing TypeScript files or reviewing TypeScript code.` |

### Negative Triggers

Include when to **NOT** load the skill to avoid conflicts with sibling skills. This is critical:

```markdown
Do NOT load for: generic Markdown rendering to HTML, plain text formatting, or when no PDF output is requested.
```

## Writing the Body

### Complete Over Compact

There is no length limit beyond what fits in `tool_output`. A skill is exactly as long as its content requires — 60 lines or 1,000. Never cut, compress, or relocate required information to make the file shorter. The failure mode that matters is the model lacking information it needed, not a long file.

Exclude only content that carries no information:
- Explanations of what well-known libraries, frameworks, or concepts are
- Restatements of tool descriptions injected automatically
- Boilerplate sections added for structural symmetry

Test for every line: "does the model lack this?" If yes, keep it.

### Concrete Over Abstract

Show actual code, actual templates, actual patterns. Input/output examples are more effective than descriptions.

```typescript
// Good — actual pattern with real names
@Controller('achievements')
@ApiTags('Achievements')
@JwtAuth()
export class AchievementController { ... }

// Bad — abstract description
// "Controllers should use appropriate guards and decorators."
```

### Structure Guidance

| Task Type | Freedom Level | Structure |
|-----------|--------------|-----------|
| Workflow automation (exact steps) | Low | Numbered steps, validation gates |
| Convention / style | Medium | Patterns, examples, anti-patterns |
| Guidance / advice | High | Principles, examples, context rules |

### Source of Truth Hierarchy

When rules might conflict with other sources, state the priority:

```markdown
## Source of Truth Hierarchy

When rules conflict, apply in this order:

1. Repository lint + compiler rules
2. Existing local pattern in the nearest module
3. This skill's defaults
```

### Tool References

Reference tools by bare name: `file_read`, `edit`, `bash`. Do not restate generic parameter documentation. Document project-specific values the model cannot infer: required flags, environment names, package-manager flags, or API headers.

## Skill Scoping

- **One skill per trigger context.** A skill covers one coherent domain or workflow. If two halves would load in different situations, split them into two skills.
- **Extend before creating.** When new content shares an existing skill's trigger context, add it there. Create a new skill only for a genuinely different trigger context.
- **Sibling descriptions must discriminate.** If two skills' descriptions could both match the same request, write them so any given request lands clearly on exactly one skill.
- **One owner per topic.** When domains touch, exactly one skill owns the topic and others defer to it by name. Never duplicate another skill's rules.

## Skills Directory Structure

Keep related scripts, references, and templates beside `SKILL.md`:

```
skills/my-skill/
├── SKILL.md
├── scripts/
│   └── validate.sh
└── references/
    └── policy.md
```

Paths written inside the skill are relative to the directory containing `SKILL.md`. The directory form is recommended because it gives supporting files a private base directory.

Supporting file contents are not loaded automatically. The agent reads them when the skill directs it to.

## Discovery and Location

OpenCode automatically searches these locations (lower to higher precedence):

| Scope | Path |
|-------|------|
| Global compatibility | `~/.claude/skills`, `~/.agents/skills` |
| Global | `~/.config/opencode/skills` |
| Project | `.opencode/skills` |
| Project compatibility | `.claude/skills`, `.agents/skills` |

Sources registered from lower to higher precedence — later sources override earlier ones with the same ID.

## Skill Template

Use this as a starting point for new skills:

```markdown
---
name: skill-name
description: What it does and when to use it, in third person, with literal trigger phrases. Do NOT load for X or Y.
---

# Skill Title

## Purpose

One paragraph: what the skill does and who it serves.

## Core Rules

The non-negotiable constraints. 3-7 bullet points.

## Workflow

Step-by-step instructions. Numbered when order matters.

## Examples

Input → actions → result.

## Anti-Patterns

What to avoid. Flat bullet list.

## Troubleshooting

Problem → cause → fix. (optional)
```

## Anti-Patterns

- Missing YAML frontmatter — skill becomes invisible to discovery
- `name` field doesn't match directory name
- Descriptions padded with synonymous trigger phrases — "Word docs, Word documents, docx files" repeats one situation four times
- Request-cued skills with descriptions too sparse to trigger reliably — under-triggering fails silently
- Sibling skills whose descriptions both match the same request — the model loads the wrong one
- Duplicating another skill's rules instead of deferring to it by name
- Splitting skill content across companion files that require an additional load
- Cutting required content to keep the file short — completeness wins over brevity
- Using XML angle brackets in frontmatter — injected into system prompt, breaks parsing
- Writing descriptions in first person or imperative ("Use this to") instead of third person
- Adding boilerplate that the model already knows from its own context

## Pre-Flight Checklist

Before finalizing a skill, verify:

- [ ] Frontmatter `name` matches directory name exactly
- [ ] Description is ≤ 1024 characters, no XML brackets
- [ ] Description is in third person and includes trigger phrases
- [ ] Description includes negative triggers (when NOT to load)
- [ ] Body is self-contained — no references to untrusted external files
- [ ] All paths inside the skill are relative to SKILL.md's directory
- [ ] Sibling skills have discriminating descriptions
- [ ] Concrete examples over abstract descriptions
- [ ] No boilerplate the model already knows
