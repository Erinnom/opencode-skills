---
name: pdf-document
description: Generate professional PDF documents from Markdown or LaTeX using a branded template, including a Markdown-to-pure-LaTeX parity workflow so a .tex project (e.g. Overleaf) renders identically to the Markdown output. Load when the user asks to create, write, or convert a document to PDF — reports, technical notes, documentation, changelogs, READMEs — or to port a Markdown document into a LaTeX-only project. Do NOT load for generic Markdown rendering to HTML, plain text formatting, or when no PDF output is requested.
license: CC-BY-NC-4.0
last_verified: 2026-12-07
---

# Skill: PDF Document Template

## Scope

Generate professional PDF documents styled with a branded template. Uses the official template from the git repo with `template-style.sty` for consistent visual identity (Carlito font, accent colors, headers, footers, callouts, styled tables).

## Core Rules

1. **Always use the template** — never generate a PDF without `template-style.sty`. No exceptions.
2. **Never modify the original template files** — always clone or download them from the repo and copy to a working directory.
3. **Always fetch the latest template** before starting — check the git repo for updates.
4. **Always use `xelatex`** — required by `fontspec` and Carlito font loading.
5. **Always set `lang: fr`** in YAML frontmatter for French typography support.
6. **Make SKILL.md self-contained** — all instructions are here. Read supporting files from the template only when directing the agent to compile.

## Workflow — Markdown (Recommended)

1. **Clone template repo** to a temporary working directory:
    ```bash
    TEMP_DIR=$(mktemp -d)
    git clone --depth 1 https://github.com/Erinnom/pdf-template.git "$TEMP_DIR"
    cp "$TEMP_DIR"/* .
    ```
    Then copy these files to your working directory:
    ```
    template.md          → document source
    template.latex       → pandoc template
    template-style.sty   → style package (must be accessible)
    callouts.lua         → pandoc Lua filter
    ```

    Then verify compatibility patches (TeX Live 2026+). The template repo already includes both fixes upstream (commit `df035de`, 2026-12-01): `numbers=none` removed from listings, and `\newcounter{none}` present for longtable (pandoc generates `\def\LTcaptype{none}`). Patch only when a marker is missing — blindly re-applying the longtable patch duplicates `\newcounter{none}` and corrupts the template (`Missing \begin{document}` error):
    ```bash
    # listings fix: apply only if numbers=none is still present
    grep -q 'numbers=none' template-style.sty && \
      sed -i 's/  keepspaces=true, showstringspaces=false, numbers=none,$/  keepspaces=true, showstringspaces=false,/' template-style.sty
    # longtable fix: apply only if the "none" counter is missing
    grep -q 'newcounter{none}' template.latex || \
      sed -i '/^\\usepackage{calc}/a \\makeatletter\n\\newcounter{none}\n\\makeatother' template.latex
    ```

2. **Write content** using `template.md` as the source structure.

3. **Fill the YAML frontmatter** — required fields:
   ```yaml
   title: "Document title"
   author:
     - Full Name
   date: \today
   lang: fr
   institution: ""
   version: "v1.0"
   confidentiality: "Interne"
   accent: "243B4A"
   ```

   Optional fields:
   - `subtitle`, `toc`, `toc-title`, `toc-depth`, `numbersections`, `titlepage`, `copyright`, `changelog-title`, `changelog` (array of `version`, `date`, `author`, `changes`), `abstract`, `abstract-title`, `logo`, `logo-width`, `logo-header`

4. **Compile** via pandoc:
   ```bash
   pandoc SOURCE.md -o OUTPUT.pdf --pdf-engine=xelatex \
     --template=template.latex \
     --lua-filter=callouts.lua \
     --highlight-style=tango
   ```

5. **Validate layout** — every document must pass the overlap check before delivery:
   ```bash
   python3 scripts/check_overlap.py OUTPUT.pdf   # path relative to this skill's directory
   ```
   Exit code 0 and `0 overlap(s)` = OK. Any reported overlap means a table column is too narrow for its content: fix the source (see **Tables** below), recompile, re-run until clean.

## Workflow — LaTeX Pure

Two cases — pick based on whether a Markdown source exists.

### A. Document authored directly in LaTeX

1. **Clone template repo** and copy `template.tex` and **`template-style.sty`** to working directory.

2. **Edit the preamble** — modify the redefined commands:
   ```latex
   \renewcommand{\docTitle}{My Document}
   \renewcommand{\docAuthor}{Author Name}
   \renewcommand{\tplChangelog}{%
     \tplChangelogRow{v1.0}{01/01/2026}{Author}{Initial version}%
   }
   ```
   `\tplDocVersion`, `\tplDocConfidentiality` and `\tplCopyright` must resolve to *defined* macros — define `\docVersion`, `\docConfidentiality`, `\docCopyright` (empty is fine) and point them there, or the cover aborts compilation with `Undefined control sequence`.

3. **Compile** and validate:
   ```bash
   latexmk -xelatex -interaction=nonstopmode SOURCE.tex
   python3 scripts/check_overlap.py SOURCE.pdf
   ```

### B. Markdown source that must render identically in a LaTeX-only project (e.g. Overleaf)

When the deliverable is a `.tex` file in a project that cannot run pandoc, but the document must look like the Markdown workflow's output, **never handcraft the tables or layout** — generate the body with pandoc + the template's own Lua filter, then wrap it in a parity preamble. Hand-written `tabularx`/`p{}`-width tables always diverge from the reference (page splitting, header colors, column widths, rule alignment).

1. **Prepare the Markdown source** (e.g. from an existing note):
   - Strip the YAML frontmatter (the metadata goes into the preamble as `\docTitle` etc.).
   - Shift heading levels so top-level headings are single `#` (pandoc maps `#` → `\section`; `##` would land one level too low). Never touch `#` comments inside code fences.
   - Keep manual section numbers in headings as-is — LaTeX auto-numbering is disabled in step 6.

2. **Generate the body**:
   ```bash
   pandoc -f markdown --lua-filter=callouts.lua -t latex SOURCE.md -o body.tex
   ```
   `callouts.lua` is the single source of truth for table styling: longtables with accent-colored bold header cells (`\cellcolor{accent}`), alternating `accent!7` rows, accent `\bottomrule`, splittable across pages with repeated headers. Do not restyle them yourself.

3. **Fix code blocks** — pandoc emits `Shaded`/`Highlighting` environments that only exist inside `template.latex`. Replace each block: unwrap the `\NormalTok{…}`-style token wrappers and `{-}` escapes, then wrap the plain text in the template's own `codebox` (defined in `template-style.sty`):
   ```latex
   \begin{codebox}
   \begin{Verbatim}[breaklines]
   plain code text
   \end{Verbatim}
   \end{codebox}
   ```

4. **Parity preamble** — after `\usepackage{template-style}` and babel:
   ```latex
   \usepackage{longtable}
   \usepackage{calc}     % pandoc column specs use \real
   \usepackage{seqsplit} % only if the source contains long hashes
   \AtBeginEnvironment{longtable}{\footnotesize\setlength{\tabcolsep}{4pt}\renewcommand{\arraystretch}{1.05}}
   \makeatletter
   \newcounter{none}     % pandoc emits \def\LTcaptype{none} for captionless tables
   \patchcmd\longtable{\par}{\if@noskipsec\mbox{}\fi\par}{}{}
   \makeatother
   \renewenvironment{Shaded}{\begin{codebox}}{\end{codebox}}
   ```
   (`etoolbox`, needed by `\AtBeginEnvironment`/`\patchcmd`, is already loaded by `template-style.sty`.)

5. **Metadata in the preamble** (from the frontmatter): `\docTitle`, `\docSubtitle`, `\docAuthor`, `\docInstitution`, `\docVersion`, `\docConfidentiality`, `\definecolor{accent}{HTML}{...}`. Authors are joined with ` \\ ` (one per line) on the cover but comma-separated in `\tplFooterText` and `pdfauthor`. Leave `\renewcommand{\tplChangelog}{}` empty when the source has no changelog.

6. **Cover, TOC, numbering**:
   ```latex
   \setcounter{secnumdepth}{-1} % manual numbers in headings (case B)
   \setcounter{tocdepth}{2}
   \begin{document}
   \tplMakeCover{\docTitle}{\docSubtitle}{Author One \\ Author Two}{\today}{\docInstitution}
   \tableofcontents
   \clearpage
   ```
   Then the body, then `\end{document}`.

7. **Compile, validate, verify parity**:
   ```bash
   latexmk -xelatex -interaction=nonstopmode SOURCE.tex   # 0 errors, 0 Overfull hbox
   python3 scripts/check_overlap.py SOURCE.pdf            # 0 overlaps
   ```
   When a reference PDF of the same Markdown exists (compiled via the Markdown workflow), verify parity with pymupdf: same page count; identical cover text; same table header/alternating-row fill colors and counts (`page.get_drawings()` fills); same table column x-positions (span bboxes). Fix any divergence in the steps above, never by tweaking the compiled output.

## Logo

The logo adapts to context (project, client, organization). Two approaches:

### User-provided logo
If the user supplies a logo file or path, integrate it via metadata:

Markdown frontmatter:
```yaml
logo: "logo.png"
logo-width: "5cm"
logo-header: "logo.png"
```

LaTeX preamble:
```latex
\renewcommand{\tplLogo}{logo.png}
\renewcommand{\tplLogoWidth}{5cm}
\renewcommand{\tplHeaderLogo}{logo.png}
```

### Automatic download
If no logo is provided and context implies one is needed (project name, organization, client mentioned):

1. Identify the entity from the document context
2. Download the logo as `.png` to the working directory alongside the document
3. Reference it relatively in the metadata (e.g., `logo: "logo.png"`)

### Logo types
- **`logo`** — main logo on cover page (page 1)
- **`logo-header`** — small logo in top-right of every page header
- **`logo-width`** — max width of cover page logo (default: `5cm`)

## Content Conventions

### Callouts (encadrés)

Markdown syntax with `callouts.lua` filter:
```markdown
 ::: note
 Complementary information.
 :::

 ::: tip
 Tip or best practice.
 :::

 ::: {.warning title="Custom Title"}
 Warning to read before proceeding.
 :::

 ::: important
 Critical information not to miss.
 :::
```

### Tables
```markdown
| Column 1    | Column 2   |
|:------------|:----------:|
| Left data   | Centered   |
| Right data  |      Value |
```

**Column widths and overlaps.** When any source row of a pipe table exceeds ~72 characters, pandoc assigns **relative column widths** proportional to the dash counts in the delimiter row. A column whose width is smaller than its longest *unbreakable* token (monospace domains, IP addresses, bold words, URLs) makes that token spill into the neighbouring column — text visually overlaps in the PDF. Rules:

- Size each delimiter row proportionally to the longest unbreakable token of its column, not to the average content. Domains break only at hyphens; IP addresses and bold words never break.
- Take width away from prose columns (they wrap fine) and give it to token-heavy ones.
- After compiling, always run `scripts/check_overlap.py OUTPUT.pdf` (Workflow step 5) — it detects overlaps by word bounding boxes and reports page + words.

### Code blocks
Always specify the language for syntax highlighting:
```python
code here
```

### Images
```markdown
![Figure caption](path/image.png){width=80%}
```

## Anti-Patterns

- **Do NOT** use `pdflatex` — the template requires `xelatex` for fontspec and Carlito
- **Do NOT** use `lualatex` — same reason, Carlito is configured for XeLaTeX
- **Do NOT** reference content outside SKILL.md as if always available
- **Do NOT** add XML angle brackets to frontmatter (injected into system prompt)
- **Do NOT** use `template.md` as a starting point without first reading `template.latex` to understand pandoc variable substitution
- **Do NOT** generate PDFs with generic pandoc templates — always use `template.latex`
- **Do NOT** hardcode absolute paths in compiled output — use relative paths for logos and images
- **Do NOT** handcraft tables in a pure-LaTeX document to mimic the template's styling — generate the body with pandoc + `callouts.lua` (Workflow B); hand-written `p{}` widths and `tabularx` always diverge from the reference output (page splits, colors, rule alignment)

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| Font not found | `xelatex` not used or Carlito not installed | Ensure `xelatex` engine and Carlito font available |
| Style not found | `template-style.sty` not in compilation directory | Clone repo and copy `.sty` to working directory alongside source |
| Callouts not styled | `callouts.lua` not applied | Include `--lua-filter=callouts.lua` in pandoc flags |
| Chinese characters fail | Wrong engine for CJK | Use `xelatex` with appropriate font |
| TOC blank | TOC needs two passes | Run compilation twice or use `latexmk` |
| Text overlaps in tables | Pipe-table column narrower than an unbreakable token (relative widths from delimiter row) | Rebalance delimiter dash counts per the **Tables** rules; verify with `scripts/check_overlap.py` |
| `Illegal unit of measure` / `Missing number, treated as zero` inside pandoc tables | `calc` package not loaded — pandoc column specs use `\real` | Add `\usepackage{calc}` to the preamble |
| `No counter 'none' defined` | pandoc emits `\def\LTcaptype{none}` for captionless tables | Add `\makeatletter\newcounter{none}\makeatother` |
| Compilation aborts on `\tplDocVersion` (or confidentiality/copyright) at `\begin{document}` | The style redefines them to reference user macros that are not defined | Define `\docVersion`, `\docConfidentiality`, `\docCopyright` (empty allowed) |
| Tables look different from the Markdown output | Handcrafted `tabularx`/`p{}` tables instead of the filter's longtables | Use Workflow B: pandoc + `callouts.lua`, then verify parity per its step 7 |
