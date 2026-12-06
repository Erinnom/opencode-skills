---
name: pdf-read
description: Extract and analyze text from PDF files using the pdftotext command. Load when the user asks to read, open, summarize, search, or extract text/content from a PDF, or when a task requires understanding what a .pdf file contains. Do NOT load for creating, generating, or converting documents to PDF — the pdf-document skill owns that.
---

# Skill: pdf-read

## Purpose

Read PDF files efficiently by converting them to plain text with `pdftotext` once, then working against the text file. Never feed PDF binaries into context directly.

## Core Rules

- **Always extract PDF content with the `pdftotext` command.** Never use Python PDF libraries (pypdf, pdfplumber, PyMuPDF), never pipe PDF bytes, and do not use the `read` tool directly on the `.pdf` file — PDFs are binary/compressed and waste tokens or fail.
- Convert once to a `.txt` file, then iterate on the text with `grep` and `read` (offset/limit) instead of re-converting.
- For large PDFs, convert once, then search first (`grep -n`) before reading large slices.
- Keep derived `.txt` files out of the repo — write them under `/tmp/opencode/` unless the user wants them kept.

## Workflow

1. Check the file exists and get its size: `ls -lh file.pdf`
2. Convert the whole PDF to text:

   ```bash
   pdftotext file.pdf /tmp/opencode/file.txt
   ```

3. Inspect the text cheaply before reading it:

   ```bash
   wc -l /tmp/opencode/file.txt
   grep -n -i "keyword" /tmp/opencode/file.txt
   ```

4. Read relevant portions with the `read` tool (offset/limit) or `sed -n '100,200p'`.
5. For specific pages only, extract a page range:

   ```bash
   pdftotext -f 1 -l 5 file.pdf -   # pages 1-5 to stdout
   ```

## Useful Flags

| Flag | Use when |
|------|----------|
| `-` as output path | Piping/short docs; you want stdout instead of a file |
| `-layout` | The PDF has columns, tables, or forms — preserves visual layout |
| `-f N -l M` | Extract only pages N through M |
| `-raw` | Reading order is scrambled (rarely needed; try default first) |
| `-enc UTF-8` | Non-ASCII text gets mangled (usually already default) |
| `-nopgbrk` | You don't want form-feed page separators between pages |

Example combining flags:

```bash
pdftotext -layout -f 10 -l 20 report.pdf /tmp/opencode/report-p10-20.txt
```

## Scanned PDFs

If `pdftotext` succeeds but the output is empty or nearly empty while the PDF visibly has pages, the document is a scanned image with no text layer. Tell the user, then options are OCR (e.g., `ocrmypdf`/`tesseract` if installed) or viewing page images — do not silently claim the PDF is empty.

## Anti-Patterns

- Using the `read` tool or `cat` directly on a `.pdf` file.
- Writing a Python script with pypdf/pdfplumber/PyMuPDF when `pdftotext` does the job.
- Re-running `pdftotext` for every question instead of grepping the already-converted `.txt`.
- Dumping a 300-page conversion into context whole — locate sections with `grep -n` first.
- Silently reporting "the PDF is empty" for scanned documents without checking.
