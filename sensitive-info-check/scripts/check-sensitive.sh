#!/usr/bin/env bash
# check-sensitive.sh — Scan files for sensitive information
# Usage: check-sensitive.sh <path> [options]
#   <path> can be a file, directory, or stdin (via -)
# Options:
#   --no-color     Disable ANSI colors
#   --strict       Flag potential/false positives
#   --exclude P1,P2,...  Comma-separated gitignore-style patterns
#   --report       Output as JSON summary

set -euo pipefail

# ── Defaults ──────────────────────────────────────────────────────────
STRICT=0
NO_COLOR=0
JSON_REPORT=0
EXCLUDE_PATTERNS=""
FINDINGS=()
CRITICAL_COUNT=0
HIGH_COUNT=0
MEDIUM_COUNT=0
LOW_COUNT=0
TOTAL_FILES=0

# ── Color helpers ─────────────────────────────────────────────────────
if [[ "$NO_COLOR" -eq 1 ]]; then
  RED=""; YELLOW=""; GREEN=""; BLUE=""; BOLD=""; RESET=""
else
  RED=$'\033[0;31m'; YELLOW=$'\033[0;33m'; GREEN=$'\033[0;32m'
  BLUE=$'\033[0;34m'; BOLD=$'\033[1m'; RESET=$'\033[0m'
fi

# ── Argument parsing ──────────────────────────────────────────────────
TARGET=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-color)  NO_COLOR=1; shift ;;
    --strict)    STRICT=1; shift ;;
    --report)    JSON_REPORT=1; shift ;;
    --exclude)   EXCLUDE_PATTERNS="$2"; shift 2 ;;
    -)           TARGET="-"; shift ;;
    -*)          echo "Unknown option: $1" >&2; exit 1 ;;
    *)           TARGET="$1"; shift ;;
  esac
done

if [[ -z "$TARGET" ]]; then
  echo "Usage: check-sensitive.sh <path|-> [--no-color] [--strict] [--exclude P1,P2] [--report]"
  exit 1
fi

# ── Collect files ─────────────────────────────────────────────────────
collect_files() {
  local target="$1"
  if [[ "$target" == "-" ]]; then
    cat
    return
  fi
  if [[ -d "$target" ]]; then
    find "$target" -type f \
      ! -name "*.o" ! -name "*.o.*" ! -name "*.so" ! -name "*.a" \
      ! -name "*.min.js" ! -name "*.min.css" \
      ! -path "*/node_modules/*" ! -path "*/.git/*" \
      ! -path "*/vendor/*" ! -path "*/.venv/*" ! -path "*/venv/*" \
      ! -path "*/__pycache__/*" ! -path "*/.pytest_cache/*" \
      2>/dev/null
  elif [[ -f "$target" ]]; then
    echo "$target"
  fi
}

# ── Exclusion helper ──────────────────────────────────────────────────
should_exclude() {
  local filepath="$1"
  [[ -z "$EXCLUDE_PATTERNS" ]] && return 1
  IFS=',' read -ra EXCLUDES <<< "$EXCLUDE_PATTERNS"
  for pattern in "${EXCLUDES[@]}"; do
    pattern=$(echo "$pattern" | xargs)
    if [[ "$filepath" == $pattern ]]; then
      return 0
    fi
  done
  return 1
}

# ── Finding accumulator ───────────────────────────────────────────────
add_finding() {
  local severity="$1" file="$2" line_num="$3" description="$4" match="$5"
  FINDINGS+=("${severity}~${file}~${line_num}~${description}~${match}")
  case "$severity" in
    CRITICAL) ((CRITICAL_COUNT++)) || true ;;
    HIGH)     ((HIGH_COUNT++)) || true ;;
    MEDIUM)   ((MEDIUM_COUNT++)) || true ;;
    LOW)      ((LOW_COUNT++)) || true ;;
  esac
}

# ── Scan a single file ────────────────────────────────────────────────
scan_content() {
  local file="$1"
  local line_num=0

  # Skip binary files
  if file "$file" 2>/dev/null | grep -qiE 'binary|executable|image|archive|compressed|ELF|PE32|data$'; then
    return
  fi

  # Only scan text files: bail out on NUL bytes (the only true binary marker).
  # NOTE: do NOT count non-printable bytes — multibyte UTF-8 punctuation
  # (em dashes, accents) would make legit docs look binary and skip them.
  local nul_bytes
  nul_bytes=$(head -c 8192 "$file" | tr -dc '\000' | wc -c)
  if [[ "$nul_bytes" -gt 0 ]]; then
    return
  fi

  while IFS= read -r line || [[ -n "$line" ]]; do
    ((line_num++)) || true

    # ── CRITICAL: Credentials & Keys ────────────────────────────────
    if echo "$line" | grep -qiE 'password\s*[:=]\s*["'"'"'][^"'"'"']{6,}|PASSWD\s*[:=]\s*\S+|passwd\s*[:=]\s*["'"'"'][^"'"'"']{6,}|PW\s*[:=]\s*["'"'"'][^"'"'"']{6,}'; then
      add_finding "CRITICAL" "$file" "$line_num" "Credential in code/config" "$line"
    fi
    if echo "$line" | grep -qE -- '-----BEGIN (RSA |DSA |EC |OPENSSH |PGP )?PRIVATE KEY-----'; then
      add_finding "CRITICAL" "$file" "$line_num" "Private key block detected" "PRIVATE KEY"
    fi
    if echo "$line" | grep -qE '(sk|xsk)-[a-zA-Z0-9]{46}'; then
      add_finding "CRITICAL" "$file" "$line_num" "SSH secret key" "$line"
    fi
    if echo "$line" | grep -qE 'gh[pousr]_[a-zA-Z0-9]{20,}|github_pat_[a-zA-Z0-9]{22,}|gho_[a-zA-Z0-9]{40,}'; then
      add_finding "CRITICAL" "$file" "$line_num" "GitHub token" "$line"
    fi
    if echo "$line" | grep -qE 'ghp_[a-zA-Z0-9]{36}|gho_[a-zA-Z0-9]{36}|ghu_[a-zA-Z0-9]{36}|ghs_[a-zA-Z0-9]{36}|ghr_[a-zA-Z0-9]{36}'; then
      add_finding "CRITICAL" "$file" "$line_num" "GitHub OAuth token" "$line"
    fi
    if echo "$line" | grep -qE 'AKIA[0-9A-Z]{16}'; then
      add_finding "CRITICAL" "$file" "$line_num" "AWS Access Key ID" "$line"
    fi
    if echo "$line" | grep -qE 'AV[0-9A-Za-z]{159}|AS[0-9A-Za-z]{159}'; then
      add_finding "CRITICAL" "$file" "$line_num" "AWS Secret Access Key" "$line"
    fi
    if echo "$line" | grep -qiE 'AIza[0-9A-Za-z_-]{35}|AIoa[0-9A-Za-z_-]{35}'; then
      add_finding "CRITICAL" "$file" "$line_num" "Google API key" "$line"
    fi
    if echo "$line" | grep -qiE '//maps\.googleapis\.com/maps/api/[a-zA-Z]+/key=[a-zA-Z0-9,-]+'; then
      add_finding "CRITICAL" "$file" "$line_num" "Google Maps API key in URL" "$line"
    fi
    if echo "$line" | grep -qE 'SG\.[a-zA-Z0-9]{22}\.[a-zA-Z0-9]{40}|mailgun[a-zA-Z0-9_-]{20,}|MG_[a-zA-Z0-9]{20,}'; then
      add_finding "CRITICAL" "$file" "$line_num" "SendGrid/Mailgun API key" "$line"
    fi
    if echo "$line" | grep -qE 'xox[baprs]-[0-9a-zA-Z-]+'; then
      add_finding "CRITICAL" "$file" "$line_num" "Slack token" "$line"
    fi
    if echo "$line" | grep -qE 'eyJ[a-zA-Z0-9_-]{10,}\.[a-zA-Z0-9_-]{10,}'; then
      add_finding "CRITICAL" "$file" "$line_num" "JWT token" "$line"
    fi
    if echo "$line" | grep -qE '(mps_live|mPS)_[a-f0-9]{24}_[a-zA-Z0-9]{20}|rk_live_[a-zA-Z0-9]{24}|rk_test_[a-zA-Z0-9]{24}'; then
      add_finding "CRITICAL" "$file" "$line_num" "Stripe API key" "$line"
    fi
    if echo "$line" | grep -qE 'xox[bp]-[0-9]{10,}-[0-9]{10,}-[a-zA-Z0-9]{20,}'; then
      add_finding "CRITICAL" "$file" "$line_num" "Slack bot/user token" "$line"
    fi
    if echo "$line" | grep -qE -- '-----BEGIN PGP PRIVATE KEY BLOCK-----'; then
      add_finding "CRITICAL" "$file" "$line_num" "PGP private key" "$line"
    fi
    if echo "$line" | grep -qiE '(slack|github|gitlab|bitbucket|jira|zoom|twilio|sendgrid|mailgun|datadog|newrelic|heroku)_[a-zA-Z0-9_-]{20,}'; then
      add_finding "CRITICAL" "$file" "$line_num" "Service token in variable name" "$line"
    fi
    if echo "$line" | grep -qiE 'AWS_SECRET_ACCESS_KEY\s*[:=]\s*["'"'"'][^"'"'"']{20,}'; then
      add_finding "CRITICAL" "$file" "$line_num" "AWS Secret Key in env" "$line"
    fi
    if echo "$line" | grep -qiE 'DB_URL\s*[:=]\s*["'"'"'][^"'"'"']*://[^"'"'"']+:.[^"'"'"']+@'; then
      add_finding "CRITICAL" "$file" "$line_num" "Database URL with password" "$line"
    fi
    if echo "$line" | grep -qiE 'mongodb(\+srv)?://[^"'"'"']+:.[^"'"'"']+@'; then
      add_finding "CRITICAL" "$file" "$line_num" "MongoDB connection string with credentials" "$line"
    fi
    if echo "$line" | grep -qiE 'postgresql://[^"'"'"']+:.[^"'"'"']+@'; then
      add_finding "CRITICAL" "$file" "$line_num" "PostgreSQL connection string with credentials" "$line"
    fi
    if echo "$line" | grep -qiE 'redis://:[^"'"'"']+@'; then
      add_finding "CRITICAL" "$file" "$line_num" "Redis URL with password" "$line"
    fi

    # ── HIGH: PII ───────────────────────────────────────────────────
    if echo "$line" | grep -qE '[0-9]{3}[-. ][0-9]{3}[-. ][0-9]{4}'; then
      add_finding "HIGH" "$file" "$line_num" "Phone number pattern" "$line"
    fi
    if echo "$line" | grep -qiE '[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}'; then
      add_finding "HIGH" "$file" "$line_num" "Email address" "$line"
    fi
    if echo "$line" | grep -qE '[0-9]{3}-[0-9]{2}-[0-9]{4}'; then
      add_finding "HIGH" "$file" "$line_num" "Social security number pattern (US)" "$line"
    fi
    if echo "$line" | grep -qE '[0-9a-fA-F]{2}(:[0-9a-fA-F]{2}){5,5}|[0-9a-fA-F]{4}\.[0-9a-fA-F]{4}\.[0-9a-fA-F]{4}'; then
      add_finding "HIGH" "$file" "$line_num" "MAC address" "$line"
    fi
    if echo "$line" | grep -qE '[0-9]{2}/[0-9]{2}/[0-9]{4}'; then
      add_finding "HIGH" "$file" "$line_num" "US date format (MM/DD/YYYY)" "$line"
    fi

    # ── HIGH: Home directory paths (OS username exposure) ───────────
    # Absolute paths containing the current user's home leak the OS
    # username — a common leak vector in docs and config examples.
    if [[ -n "${USER:-}" ]] && echo "$line" | grep -qE "/(home|Users)/${USER}([^a-zA-Z0-9_-]|$)"; then
      add_finding "HIGH" "$file" "$line_num" "Absolute path in current user's home (leaks OS username)" "$line"
    fi
    if echo "$line" | grep -qiE '[a-z]:[\\/][Uu]sers[\\/][a-zA-Z0-9_.-]+'; then
      add_finding "HIGH" "$file" "$line_num" "Windows user profile path (leaks OS username)" "$line"
    fi
    if echo "$line" | grep -qE '/(home|Users)/[a-zA-Z_][a-zA-Z0-9_-]+'; then
      if [[ -z "${USER:-}" ]] || ! echo "$line" | grep -qE "/(home|Users)/${USER}([^a-zA-Z0-9_-]|$)"; then
        if ! echo "$line" | grep -qE '/(home|Users)/(user|username|example|placeholder|yourname|someone|foo|bar)([^a-zA-Z0-9_-]|$)'; then
          add_finding "MEDIUM" "$file" "$line_num" "Absolute home directory path (username exposure)" "$line"
        fi
      fi
    fi

    # ── HIGH: Network & Infrastructure ──────────────────────────────
    if echo "$line" | grep -qiE '(anssi|dgse|dcg|dinum|cnrs|inria|cedint|nist|cisa|cncg|direction générale)'; then
      add_finding "HIGH" "$file" "$line_num" "French government/defense agency" "$line"
    fi
    if echo "$line" | grep -qE '([0-9]{1,3}\.){3}[0-9]{1,3}'; then
      add_finding "HIGH" "$file" "$line_num" "IP address (IPv4)" "$line"
    fi
    if echo "$line" | grep -qE '10\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}|172\.(1[6-9]|2[0-9]|3[01])\.[0-9]{1,3}\.[0-9]{1,3}|192\.168\.[0-9]{1,3}\.[0-9]{1,3}'; then
      add_finding "HIGH" "$file" "$line_num" "Private IP address (RFC1918)" "$line"
    fi
    if echo "$line" | grep -qE '169\.254\.[0-9]{1,3}\.[0-9]{1,3}'; then
      add_finding "HIGH" "$file" "$line_num" "Link-local address" "$line"
    fi
    if echo "$line" | grep -qiE 'subnet\s*[:=]\s*[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}/[0-9]{1,2}'; then
      add_finding "HIGH" "$file" "$line_num" "Subnet/CIDR notation" "$line"
    fi
    if echo "$line" | grep -qiE 'vlan\s*[:=]\s*[0-9]+|VLAN\s*[:=]\s*[0-9]+|VLAN name'; then
      add_finding "HIGH" "$file" "$line_num" "VLAN reference" "$line"
    fi
    if echo "$line" | grep -qiE '(firewall|iptables|ufw)\s+(rules|config|nat|FORWARD|INPUT|OUTPUT)'; then
      add_finding "HIGH" "$file" "$line_num" "Firewall rules" "$line"
    fi
    if echo "$line" | grep -qiE '(snort|suricata|zeek|wazuh|splunk)\s+(rules|signatures|queries|config)'; then
      add_finding "HIGH" "$file" "$line_num" "IDS/SIEM config reference" "$line"
    fi
    if echo "$line" | grep -qE '[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}|[A-Z][a-z]{2}, [0-9]{2} [A-Z][a-z]{2} [0-9]{4}'; then
      add_finding "HIGH" "$file" "$line_num" "Timestamp in logs" "$line"
    fi
    if echo "$line" | grep -qiE '(private|internal|corp|lan|intranet|management|mgt)\.[-a-z0-9]+\.[-a-z]{2,}'; then
      add_finding "HIGH" "$file" "$line_num" "Internal hostname" "$line"
    fi
    if echo "$line" | grep -qE '(eth|ens|enp|eno|wlan|wlp)[0-9]+'; then
      add_finding "HIGH" "$file" "$line_num" "Network interface name" "$line"
    fi
    if echo "$line" | grep -qiE '(vpc|vnet|subnet|security.group|sg-)[0-9a-z]+'; then
      add_finding "HIGH" "$file" "$line_num" "Cloud network resource ID" "$line"
    fi

    # ── HIGH: Cyberdefense-Specific ─────────────────────────────────
    if echo "$line" | grep -qiE '(exploit|poc|CVE--[0-9]{4}-[0-9]{4,}|vulnerability|zero[ -]day)'; then
      add_finding "HIGH" "$file" "$line_num" "Vulnerability/exploit reference" "$line"
    fi
    if echo "$line" | grep -qiE '(IOC|IOA|indicator|YARA|Hunt)'; then
      add_finding "HIGH" "$file" "$line_num" "Threat intel indicator" "$line"
    fi
    if echo "$line" | grep -qiE '(chain of custody|evidence|forensic|imaging|memory dump|disk image)'; then
      add_finding "HIGH" "$file" "$line_num" "Forensics reference" "$line"
    fi
    if echo "$line" | grep -qiE '(red team|blue team|purple team)\s+(op|exercise|scenario|tactic|method)'; then
      add_finding "HIGH" "$file" "$line_num" "CTI team operation" "$line"
    fi
    if echo "$line" | grep -qiE '(kill chain|attack tree|MITRE ATT&CK|T[0-9]{4})'; then
      add_finding "HIGH" "$file" "$line_num" "MITRE ATT&CK reference" "$line"
    fi
    if echo "$line" | grep -qiE '(pentest|penetration.test|red team)\s+(report|findings|results)'; then
      add_finding "HIGH" "$file" "$line_num" "Pen test report reference" "$line"
    fi
    if echo "$line" | grep -qiE '(classification|CLASSIFICATION)\s*[:=]\s*(confidentiel|secret|top secret|restricted|RESTREINT|CONFIDENTIEL|SECRET)'; then
      add_finding "HIGH" "$file" "$line_num" "Classification marking" "$line"
    fi
    if echo "$line" | grep -qiE '(TOP SECRET|RESTREINT|CONFIDENTIEL DÉFENSE|SECRET DÉFENSE)'; then
      add_finding "HIGH" "$file" "$line_num" "French classification marking" "$line"
    fi
    if echo "$line" | grep -qiE '(malware|trojan|ransomware|rootkit|backdoor|worm)\s+(analysis|sample|hash|behavior)'; then
      add_finding "HIGH" "$file" "$line_num" "Malware analysis reference" "$line"
    fi
    if echo "$line" | grep -qiE '(revers(ing|e)?|disassembl|IDA|Ghidra|x64dbg|xref|function [0-9]+)'; then
      add_finding "HIGH" "$file" "$line_num" "Reverse engineering reference" "$line"
    fi
    if echo "$line" | grep -qiE '(breach|incident|compromise)\s+(timeline|details|scope)'; then
      add_finding "HIGH" "$file" "$line_num" "Security incident detail" "$line"
    fi
    if echo "$line" | grep -qE '(hash|sha256|md5|sha1)\s*[:=]\s*[0-9a-fA-F]{16,}'; then
      add_finding "HIGH" "$file" "$line_num" "File hash (potential malware/sample)" "$line"
    fi
    if echo "$line" | grep -qiE '(pcap|capfile|network capture)'; then
      add_finding "HIGH" "$file" "$line_num" "Network capture reference" "$line"
    fi
    if echo "$line" | grep -qiE '(staging|production|prod)\s+[-:=]\s+(url|endpoint|host|server)'; then
      add_finding "HIGH" "$file" "$line_num" "Environment reference" "$line"
    fi

    # ── MEDIUM: Infrastructure details ──────────────────────────────
    if echo "$line" | grep -qiE '[a-zA-Z0-9-]+\.[-a-z]*\.(internal|local|corp|private|lan|private)'; then
      add_finding "MEDIUM" "$file" "$line_num" "Internal domain" "$line"
    fi
    if echo "$line" | grep -qiE '(host|hostname)\s*[:=]\s*\S+\.[-a-z0-9]+\.[-a-z]{2,}'; then
      add_finding "MEDIUM" "$file" "$line_num" "Hostname with domain" "$line"
    fi
    if echo "$line" | grep -qiE '(server|db|cache|queue|worker|api|app|web)[0-9]*\.(internal|local|corp)'; then
      add_finding "MEDIUM" "$file" "$line_num" "Server name pattern" "$line"
    fi
    if echo "$line" | grep -qiE '(nginx|apache|haproxy|envoy|traefik)\s+(config|conf|location)'; then
      add_finding "MEDIUM" "$file" "$line_num" "Web server config" "$line"
    fi
    if echo "$line" | grep -qiE '(docker|kubernetes|k8s|container|pod|deployment|service\.account)\s+(config|yaml|secret)'; then
      add_finding "MEDIUM" "$file" "$line_num" "Container/orchestration" "$line"
    fi
    if echo "$line" | grep -qiE '(aws|gcp|azure|digitalocean)\s+(instance|bucket|resource|arn)'; then
      add_finding "MEDIUM" "$file" "$line_num" "Cloud resource reference" "$line"
    fi
    if echo "$line" | grep -qiE '(github|gitlab|bitbucket)\s+[-a-zA-Z0-9]+/[-a-zA-Z0-9]+'; then
      add_finding "MEDIUM" "$file" "$line_num" "Repo reference" "$line"
    fi
    if echo "$line" | grep -qiE '(travis|jenkins|github.actions|gitlab.cicd|circleci)\s+(config|yaml|workflow)'; then
      add_finding "MEDIUM" "$file" "$line_num" "CI/CD reference" "$line"
    fi

    # ── MEDIUM: Organization-specific ───────────────────────────────
    if echo "$line" | grep -qiE '(company|organization|client|customer|employer|school|university|department)\s*[:=]\s*\S+'; then
      add_finding "MEDIUM" "$file" "$line_num" "Organization reference" "$line"
    fi
    if echo "$line" | grep -qiE '(org|company|team|dept)\s*[:=]\s*["'"'"'][^"'"'"']{3,}'; then
      add_finding "MEDIUM" "$file" "$line_num" "Org name in config" "$line"
    fi

    # ── LOW: Debug/verbose info ─────────────────────────────────────
    if echo "$line" | grep -qiE '(debug|trace|verbose|DEBUG|TRACE)\s+[-:=]'; then
      add_finding "LOW" "$file" "$line_num" "Debug mode indicator" "$line"
    fi
    if echo "$line" | grep -qE 'TODO|FIXME|HACK|WORKAROUND'; then
      add_finding "LOW" "$file" "$line_num" "Development marker" "$line"
    fi
    if echo "$line" | grep -qE 'console\.log|printf.*%s|print.*%s'; then
      add_finding "LOW" "$file" "$line_num" "Debug logging" "$line"
    fi

  done < "$file"
}

# ── Scan filenames ────────────────────────────────────────────────────
scan_filenames() {
  local file="$1"
  local bname
  bname=$(basename "$file")

  if echo "$bname" | grep -qiE '\.(env|env\.[a-z]+|secret|secrets|credentials|credential)$'; then
    add_finding "CRITICAL" "$file" "0" "Sensitive filename pattern" "$bname"
  fi
  if echo "$bname" | grep -qiE '\.(key|pem|p12|pfx|jks|keystore|gpg|asc)$'; then
    add_finding "CRITICAL" "$file" "0" "Key/certificate filename" "$bname"
  fi
  if echo "$bname" | grep -qiE '\.(pcap|pcapng|memdump|dd|img|raw|ewf)$'; then
    add_finding "HIGH" "$file" "0" "Forensic capture filename" "$bname"
  fi
  if echo "$bname" | grep -qiE '(\.gitconfig|\.netrc|\.kube/config|\.docker/config\.json)$'; then
    add_finding "HIGH" "$file" "0" "Config filename with secrets" "$bname"
  fi
  if echo "$bname" | grep -qiE '(screenshots?|captures?|diagrams?|architecture|topology)\.(png|jpg|jpeg|pdf|svg|drawio)$'; then
    add_finding "MEDIUM" "$file" "0" "Visual artifact filename" "$bname"
  fi
}

# ── Color output ──────────────────────────────────────────────────────
severity_color() {
  case "$1" in
    CRITICAL) echo -n "${RED}${BOLD}" ;;
    HIGH)     echo -n "$RED" ;;
    MEDIUM)   echo -n "$YELLOW" ;;
    LOW)      echo -n "$BLUE" ;;
    *)        echo -n "" ;;
  esac
}

# ── Report output ─────────────────────────────────────────────────────
print_report() {
  echo ""
  echo "${BOLD}=== Sensitive Information Check ===${RESET}"
  echo ""

  if [[ ${#FINDINGS[@]} -eq 0 ]]; then
    echo "${GREEN}No sensitive information detected.${RESET}"
    return
  fi

  echo "Total findings: ${#FINDINGS[@]}"
  echo "  CRITICAL: $CRITICAL_COUNT"
  echo "  HIGH:     $HIGH_COUNT"
  echo "  MEDIUM:   $MEDIUM_COUNT"
  echo "  LOW:      $LOW_COUNT"
  echo ""

  if [[ "$JSON_REPORT" -eq 1 ]]; then
    echo "{"
    echo "  \"total\": ${#FINDINGS[@]},"
    echo "  \"critical\": $CRITICAL_COUNT,"
    echo "  \"high\": $HIGH_COUNT,"
    echo "  \"medium\": $MEDIUM_COUNT,"
    echo "  \"low\": $LOW_COUNT,"
    echo "  \"findings\": ["
    local first=1
    for f in "${FINDINGS[@]}"; do
      IFS='~' read -r severity file line_num description match <<< "$f"
      [[ $first -eq 0 ]] && echo "    ,"
      first=0
      echo "    {"
      echo "      \"severity\": \"$severity\","
      echo "      \"file\": \"$file\","
      echo "      \"line\": $line_num,"
      echo "      \"description\": \"$description\","
      echo "      \"match\": \"$match\""
      echo "    }"
    done
    echo "  ]"
    echo "}"
    return
  fi

  # Group by severity
  for severity in CRITICAL HIGH MEDIUM LOW; do
    local count=0
    for f in "${FINDINGS[@]}"; do
      IFS='~' read -r sev _ _ _ _ <<< "$f"
      [[ "$sev" == "$severity" ]] && ((count++)) || true
    done
    [[ $count -eq 0 ]] && continue

    local col
    col=$(severity_color "$severity")
    echo ""
    echo "$col${BOLD}[$severity] ($count)${RESET}"
    echo "────────────────────────────────────────────────────────────────────"

    for f in "${FINDINGS[@]}"; do
      IFS='~' read -r sev file line_num description match <<< "$f"
      [[ "$sev" != "$severity" ]] && continue
      local display_match="$match"
      # Trim match display to 120 chars
      display_match="${display_match:0:120}"
      echo "  ${file}:${line_num}  ${description}"
      if [[ -n "$display_match" ]]; then
        echo "    → ${display_match}"
      fi
    done
  done

  echo ""
  echo "${BOLD}=== Recommendations ===${RESET}"
  if [[ $CRITICAL_COUNT -gt 0 ]]; then
    echo "  ${RED}${BOLD}CRITICAL findings found — do NOT push or publish.${RESET}"
    echo "  Remove or redact all CRITICAL items before proceeding."
  elif [[ $HIGH_COUNT -gt 0 ]]; then
    echo "  HIGH findings found — review and redact before pushing."
  elif [[ $MEDIUM_COUNT -gt 0 ]]; then
    echo "  MEDIUM findings found — consider redacting before public sharing."
  fi
}

# ── Main ──────────────────────────────────────────────────────────────
if [[ "$TARGET" == "-" ]]; then
  # Create a temp file for stdin
  TMPFILE=$(mktemp)
  cat > "$TMPFILE"
  scan_content "$TMPFILE"
  rm -f "$TMPFILE"
else
  while IFS= read -r file; do
    [[ -z "$file" ]] && continue
    ((TOTAL_FILES++)) || true

    if should_exclude "$file"; then
      continue
    fi

    scan_content "$file"
    scan_filenames "$file"
  done < <(collect_files "$TARGET")
fi

# Print report
print_report

# Exit code: 0 = clean, 1 = findings
if [[ ${#FINDINGS[@]} -gt 0 ]]; then
  exit 1
fi
exit 0
