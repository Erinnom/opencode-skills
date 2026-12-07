#!/usr/bin/env python3
"""Check a compiled PDF for overlapping words (symptom: table columns too narrow).

Usage:
    python3 scripts/check_overlap.py DOCUMENT.pdf [MORE.pdf ...]

Why: when any source row of a pandoc pipe table exceeds --columns (default 72),
pandoc assigns RELATIVE column widths from the number of dashes in the
delimiter row. Columns that are too narrow let unbreakable content (monospace
domains/IPs, bold words, URLs) spill into neighbouring columns, so text
visually overlaps in the rendered PDF.

How: extract every word bounding box with `pdftotext -bbox-layout`, group
words into visual lines (vertical overlap >= 50% of the shorter box), and
report consecutive pairs whose x-ranges intersect by more than 0.8pt.

Exit codes: 0 = no overlaps, 1 = overlaps found, 2 = usage/error.
"""
import subprocess
import sys
import xml.etree.ElementTree as ET


def local(tag: str) -> str:
    """Strip the XHTML namespace from an ElementTree tag."""
    return tag.split("}")[-1]


def check(pdf: str) -> int:
    proc = subprocess.run(["pdftotext", "-bbox-layout", pdf, "-"],
                          capture_output=True, text=True)
    if proc.returncode != 0:
        print(f"{pdf}: pdftotext failed: {proc.stderr.strip()}")
        return 2
    try:
        root = ET.fromstring(proc.stdout)
    except ET.ParseError as exc:
        print(f"{pdf}: cannot parse bbox XML: {exc}")
        return 2

    TOL = 0.8   # horizontal tolerance in points
    YOv = 0.5   # min vertical overlap ratio to count as the same visual line
    issues = 0
    total = 0
    pno = 0
    for page in root.iter():
        if local(page.tag) != "page":
            continue
        pno += 1
        words = []
        for w in page.iter():
            if local(w.tag) == "word" and (w.text or "").strip():
                words.append((float(w.get("xMin")), float(w.get("xMax")),
                              float(w.get("yMin")), float(w.get("yMax")),
                              w.text.strip()))
        total += len(words)

        # Group words into visual lines by vertical overlap, then scan
        # consecutive x-sorted pairs for horizontal intersection.
        groups = []  # each: [yMin, yMax, [words]]
        for wd in sorted(words, key=lambda w: (w[2] + w[3]) / 2):
            placed = False
            for g in groups:
                overlap_h = min(g[1], wd[3]) - max(g[0], wd[2])
                if overlap_h > YOv * min(g[1] - g[0], wd[3] - wd[2]):
                    g[0] = min(g[0], wd[2])
                    g[1] = max(g[1], wd[3])
                    g[2].append(wd)
                    placed = True
                    break
            if not placed:
                groups.append([wd[2], wd[3], [wd]])

        for _y0, _y1, g in groups:
            g.sort(key=lambda w: w[0])
            for a, b in zip(g, g[1:]):
                if b[0] < a[1] - TOL:
                    issues += 1
                    print(f"{pdf} p.{pno}: overlap "
                          f"[{a[4]}|x>{a[1]:.1f}] / [x<{b[0]:.1f}|{b[4]}]")

    print(f"{pdf}: {total} words analysed, {issues} overlap(s)")
    return 1 if issues else 0


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    rc = 0
    for pdf in sys.argv[1:]:
        r = check(pdf)
        if r == 2:
            return 2
        rc |= r
    return rc


if __name__ == "__main__":
    sys.exit(main())