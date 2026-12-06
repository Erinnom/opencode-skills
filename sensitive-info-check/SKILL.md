---
name: sensitive-info-check
description: >
  Scan files, commits, and diffs for sensitive information before pushing to
  GitHub or publishing online. Checks for personal data, credentials, network
  topology, infrastructure details, classified markings, and other info that
  could endanger operations or individuals — especially in cyberdefense
  contexts. Load when preparing to push, create a PR, export artifacts,
  write documentation, or share code/screenshots. Triggers: git push,
  publish, check before push, sensitive info, leak, exposure, scrub, sanitize,
  before PR, before commit.
license: CC-BY-NC-4.0
---

# Sensitive Information Check

## Purpose

Prevent accidental disclosure of sensitive information in code, documentation,
commits, and diffs before they leave the machine. Covers personal data,
credentials, infrastructure, network topology, and cyberdefense-specific
sensitive content.

## Core Rules

1. **Always scan before push/PR/commit** — never assume a repo is clean
2. **Scan all output artifacts** — screenshots, PDFs, logs, config dumps, terminal captures
3. **When in doubt, redact** — if something could be sensitive, flag it
4. **Never skip a check** — partial reviews miss the thing that matters
5. **Check at multiple levels** — file content, commit messages, git history, filenames

## Sensitive Data Categories

### PII (Personally Identifiable Information)
- Full names (first + last in proximity)
- Email addresses (personal and work)
- Phone numbers, fax numbers
- Physical addresses, building names, room numbers
- Home directory paths (`/home/<user>`, `/Users/<user>`, `C:\Users\<user>`) — leak the OS username and directory layout, especially in docs and config examples
- IP addresses (IPv4 and IPv6) — internal and external
- MAC addresses
- GPS coordinates, lat/long
- Date of birth, age
- National ID numbers, social security numbers
- Passport numbers, visa numbers

### Organization-Specific (Cyberdefense Critical)
- Company/organization names and acronyms
- School/university names and departments
- Government agency names (ANSSI, DGSE, DINUM, etc.)
- Client/customer names
- Department names, team names
- Organizational structure, reporting lines
- Mission names, operation names, codenames
- Security clearance levels
- Classification markings (CONFIDENTIEL, SECRET, TOP SECRET, RESTREINT)

### Credentials & Keys
- Passwords, hashes, password files
- API keys, tokens, secrets (AWS, GCP, Azure, GitHub)
- SSH keys (private keys, fingerprints)
- TLS/SSL certificates and private keys
- GPG/PGP keys
- OAuth clients, client secrets
- Database connection strings with credentials
- `.env` files, secret management files
- JWT tokens, refresh tokens
- Webhook secrets

### Infrastructure & Network Topology
- Hostnames, server names, FQDNs
- Domain names, subdomains
- Internal IP ranges, subnets, CIDR blocks
- VLAN IDs, VLAN names
- Firewall rules, iptables rules
- Route tables, routing policies
- Load balancer configs
- CDN configurations
- DNS zone files
- Cloud resource ARNs, GCP project IDs, Azure subscription IDs
- Container registry URLs
- CI/CD pipeline configs (triggers, secrets)

### Cyberdefense-Specific
- Vulnerability scan results, exploit code
- Penetration test reports, methodology
- IDS/IPS signatures, rules (Snort, Suricata)
- SIEM queries, correlation rules
- Threat intel indicators (IOCs, IOAs)
- Malware analysis artifacts, samples, hashes
- Reverse engineering artifacts, disassembly
- Exploit development notes
- Breach details, attack timelines
- Forensic imaging files, memory dumps
- Chain of custody documentation
- Surveillance operations, monitoring configs
- Red team/blue team methodologies
- Attack trees, kill chain analyses
- MITRE ATT&CK mappings with real targets
- Zero-day vulnerability details

### Visual/Media Sensitive
- Screenshots with terminal output, logs, configs
- Photos of screens, whiteboards, documents
- Code with hardcoded values
- Architecture diagrams showing real infrastructure
- Network maps with real topology
- Chat logs with sensitive context

## Workflow

### 1. Identify the scope
Ask or determine what is being shared:
- **Commit**: scan the diff (`git diff --cached` or `git diff HEAD~1`)
- **Push**: scan staged + unstaged changes
- **PR**: scan the entire diff base..head
- **File(s)**: scan specific files or directories
- **Directory**: scan recursively
- **Entire repo**: scan all tracked files

### 2. Run the checks

Use the bundled script:
```bash
~/.config/opencode/skills/sensitive-info-check/scripts/check-sensitive.sh <path> [options]
```

Options:
- `--no-color` — no ANSI colors (for piping)
- `--strict` — flag even potential/false positives
- `--exclude <patterns>` — comma-separated gitignore-style patterns
- `--report` — output as JSON summary

### 3. Review findings

The script categorizes findings by severity:
- **CRITICAL** — credentials, keys, classified content, active infrastructure
- **HIGH** — PII, internal IPs, organization names, vulnerability data
- **MEDIUM** — hostnames, subdomains, tech stack details
- **LOW** — verbose debug info, non-sensitive config values

### 4. Remediate

For each finding:
1. **Redact** — replace with placeholder (`<REDACTED>`, `xxx`, `[REDACTED]`)
2. **Remove** — delete the file or section entirely
3. **Abstract** — replace real values with generic examples
4. **Explain** — document why it was redacted for the record

### 5. Verify

Re-run the check after remediation to confirm all findings resolved.

## Additional Checks Beyond the Script

### Git History
Sensitive data in old commits is still visible:
```bash
git log -p --all | <script> -
git log --all --diff-filter=A --name-only | while read f; do grep -rl "pattern" "$f"; done
```

### Documentation & Config Examples

README config snippets and doc examples are a common leak vector: absolute
paths like `/home/<user>/.config/app/...` reveal the operator's OS username
and home layout. The script flags the current user's home path as HIGH and
any other absolute home path as MEDIUM. When **writing** examples destined
for a repo, use:

- `~/.config/...` (tilde)
- `$HOME/.config/...` or `<config-dir>/...` (placeholders)
- Never the machine's real absolute paths

### Git LFS
If using LFS, ensure large sensitive files (images, binaries) are LFS-tracked:
```bash
git lfs track "*.png" "*.pdf" "*.pcap"
```

### .gitignore
Ensure these are always in `.gitignore`:
```
.env
.env.*
*.key
*.pem
*.p12
*.pfx
*.jks
*.keystore
secrets.yml
secrets.yaml
secrets.json
*.secret
*.secrets
var/log/*
*.log
*.pcap
*.pcapng
*.memdump
*.dd
*.img
forensics/
evidence/
screenshots/
```

### Screenshots & Images
- Check terminal output for prompts showing usernames, paths, timestamps
- Check browser devtools for network requests with real endpoints
- Check file managers for real filenames
- Check email clients for sender/recipient info
- Check IDE for file paths with real usernames/paths

### PDFs & Documents
- Check document metadata (`pdfinfo`, `exiftool`)
- Check for embedded fonts with real names
- Check for hidden text layers
- Check for tracked changes / comments

### Commit Messages
- Don't include operation names, client names, or sensitive context
- Use generic descriptions: "Fix auth flow" not "Fix client X login issue"
- Don't reference real vulnerability IDs in messages

## Anti-Patterns

- **Do NOT** rely on `.gitignore` alone — it's easy to accidentally commit before adding the pattern
- **Do NOT** use real credentials in example code — always use placeholders
- **Do NOT** include screenshots without reviewing every pixel
- **Do NOT** paste terminal output into public tools (LLMs, forums) without scrubbing
- **Do NOT** assume "it's a private repo" — private repos can be leaked
- **Do NOT** commit `.env` files even for convenience
- **Do NOT** reference real infrastructure in public discussions
- **Do NOT** include error messages that reveal internal paths, versions, or config
- **Do NOT** write absolute home paths (`/home/<user>/...`) into docs, READMEs, or config examples — use `~/...` or `<config-dir>/...` placeholders
- **Do NOT** share threat intel without verifying sources are declassified
- **Do NOT** publish architecture diagrams showing real network topology

## Pre-Push Checklist

Before any push, PR, or publication:

- [ ] Sensitive-info-check script ran and no CRITICAL/HIGH findings
- [ ] `.env` and secret files are in `.gitignore` and not committed
- [ ] Commit messages are sanitized (no sensitive context)
- [ ] Screenshots/images reviewed for embedded sensitive data
- [ ] Documentation uses generic examples, not real values
- [ ] No absolute home directory paths in docs, READMEs, or config examples
- [ ] Git history checked for previously committed secrets
- [ ] PDF/document metadata cleaned
- [ ] No real infrastructure names in public-facing content
- [ ] Classification markings removed from any shared material
- [ ] Vendor/client names approved for public use

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| Script not found | Skill not in standard location | Verify `~/.config/opencode/skills/sensitive-info-check/` exists |
| Too many false positives | Non-strict mode still catching config patterns | Review findings, use `--exclude` for safe patterns |
| Scanner flags its own source | Pattern lists (agency names, keywords) match the script's own rule lines | Expected — ignore findings pointing at `check-sensitive.sh` source lines |
| Git history still has secrets | Committing before adding to `.gitignore` | Use `git filter-repo` or `BFG Repo-Cleaner` to rewrite history |
| LFS files still visible | Not properly tracked by LFS | Add patterns to `.gitattributes` and migrate to LFS |
