#!/usr/bin/env bash

set -euo pipefail

VERSION="1.4.0"

# ── Defaults ──────────────────────────────────────────────────
INPUT=""
NO_COLOR=false
OUTPUT_FILE=""
MAX_IPS=254          # Default cap for large CIDRs
CONCURRENCY=60       # Parallel dig workers (tune as needed)
DNS_SERVER=""        # Custom resolver via -d/--dns
ALL_DNS=false        # Enable multi-resolver mode via --all-dns

# Public DNS pool used when --all-dns is set
PUBLIC_DNS=("1.1.1.1" "8.8.8.8" "9.9.9.9" "208.67.222.222")

# ── Colors (disabled if --no-color or non-TTY) ────────────────
setup_colors() {
  if $NO_COLOR || [[ ! -t 1 ]]; then
    R="" G="" Y="" C="" W="" D="" M="" NC="" BOLD=""
  else
    R='\033[0;31m'  G='\033[0;32m'  Y='\033[0;33m'
    C='\033[0;36m'  W='\033[1;37m'  D='\033[2;37m'
    M='\033[0;35m'  NC='\033[0m'    BOLD='\033[1m'
  fi
}

# Always-on ANSI (for .ansi file)
AR='\033[0;31m'  AG='\033[0;32m'  AY='\033[0;33m'
AC='\033[0;36m'  AW='\033[1;37m'  AD='\033[2;37m'
ANC='\033[0m'    ABOLD='\033[1m'  AM='\033[0;35m'

HIT="✔"  MISS="✘"  WARN="▲"  INFO="◆"  SKIP="~"  ARROW="→"

# ── Help ──────────────────────────────────────────────────────
usage() {
  cat <<EOF

  FQDN Revolver v${VERSION} — Reverse DNS & PTR Analyzer

  Usage:
    $(basename "$0") -i <target> [options]

  Targets (-i):
    Single IP       -i 10.0.0.1
    CIDR range      -i 192.168.1.0/24
    File            -i targets.txt     (IPs and/or CIDRs, one per line)

  Options:
    -i <target>     Input: IP, CIDR, or file path
    -o <prefix>     Output file prefix (creates .txt and .ansi)
    -m <int>        Max IPs to scan from large CIDRs (default: ${MAX_IPS})
    -d <dns>        Use specific DNS resolver (e.g., internal or public)
    --all-dns       Query multiple public resolvers (Cloudflare, Google, Quad9, OpenDNS)
    --no-color      Disable terminal colors
    -h, --help      Show this help
    -v, --version   Show version

  Output files:
    <prefix>.txt    Plain text (no colors) — safe for grep/awk
    <prefix>.ansi   ANSI color version — use: cat <prefix>.ansi

  PTR Classification:
    ✔  RESOLVED     Real hostname found
    ~  GENERIC PTR  ISP auto-generated reverse (e.g. 1-2-3-4.isp.net)
    ✘  NO FQDN      No PTR record at all

EOF
  exit 0
}

# ── Dependency check ──────────────────────────────────────────
need() { command -v "$1" &>/dev/null || { echo -e "${R}[!] Missing dependency: $1${NC}"; exit 1; }; }

# ── Banner (with your ASCII art) ──────────────────────────────
banner() {
  local out=""
  out+="${AC}${ABOLD}\n"
  out+="  ███████╗ ██████╗ ██████╗ ███╗   ██╗\n"
  out+="  ██╔════╝██╔═══██╗██╔══██╗████╗  ██║\n"
  out+="  █████╗  ██║   ██║██║  ██║██╔██╗ ██║\n"
  out+="  ██╔══╝  ██║▄▄ ██║██║  ██║██║╚██╗██║\n"
  out+="  ██║     ╚██████╔╝██████╔╝██║ ╚████║\n"
  out+="  ╚═╝      ╚══▀▀═╝ ╚═════╝ ╚═╝  ╚═══╝\n"
  out+="   ██████╗ ███████╗██╗   ██╗ ██████╗ ██╗   ██╗ ██╗███████╗██████╗\n"
  out+="   ██╔══██╗██╔════╝██║   ██║██╔═══██╗██║   ██║ ██║██╔════╝██╔══██╗\n"
  out+="   ██████╔╝█████╗  ██║   ██║██║   ██║██║   ██║ ██║█████╗  ██████╔╝\n"
  out+="   ██╔══██╗██╔══╝  ╚██╗ ██╔╝██║   ██║██║   ██║ ██╔╝██╔══╝  ██╔══██╗\n"
  out+="   ██║  ██║███████╗ ╚████╔╝ ╚██████╔╝███████╗╚████╔╝ ███████╗██║ ██║\n"
  out+="   ╚═╝  ╚═╝╚══════╝  ╚═══╝   ╚═════╝ ╚══════╝ ╚═══╝  ╚══════╝╚═╝ ╚═╝\n"
  out+="${AD}  FQDN Revolver v${VERSION}  •  $(date '+%Y-%m-%d %H:%M:%S')${ANC}\n"

  # Terminal (respects --no-color)
  echo -e "\n${C}${BOLD}"
  echo "  ███████╗ ██████╗ ██████╗ ███╗   ██╗"
  echo "  ██╔════╝██╔═══██╗██╔══██╗████╗  ██║"
  echo "  █████╗  ██║   ██║██║  ██║██╔██╗ ██║"
  echo "  ██╔══╝  ██║▄▄ ██║██║  ██║██║╚██╗██║"
  echo "  ██║     ╚██████╔╝██████╔╝██║ ╚████║"
  echo "  ╚═╝      ╚══▀▀═╝ ╚═════╝ ╚═╝  ╚═══╝"
  echo "   ██████╗ ███████╗██╗   ██╗ ██████╗ ██╗   ██╗ ██╗███████╗██████╗"
  echo "   ██╔══██╗██╔════╝██║   ██║██╔═══██╗██║   ██║ ██║██╔════╝██╔══██╗"
  echo "   ██████╔╝█████╗  ██║   ██║██║   ██║██║   ██║ ██║█████╗  ██████╔╝"
  echo "   ██╔══██╗██╔══╝  ╚██╗ ██╔╝██║   ██║██║   ██║ ██╔╝██╔══╝  ██╔══██╗"
  echo "   ██║  ██║███████╗ ╚████╔╝ ╚██████╔╝███████╗╚████╔╝ ███████╗██║ ██║"
  echo "   ╚═╝  ╚═╝╚══════╝  ╚═══╝   ╚═════╝ ╚══════╝ ╚═══╝  ╚══════╝╚═╝ ╚═╝"
  echo -e "${D}  FQDN Revolver v${VERSION}  •  $(date '+%Y-%m-%d %H:%M:%S')${NC}"
  echo

  # ANSI file
  printf "%b\n" "$out" >> "$ANSI_FILE"
}

# ── Generic PTR detection ─────────────────────────────────────
is_generic_ptr() {
  local ip="$1" fqdn="$2"

  local dashed dotted
  dashed=$(echo "$ip" | tr '.' '-')
  dotted="$ip"

  IFS='.' read -r a b c d <<< "$ip"
  local rev_dashed="${d}-${c}-${b}-${a}"
  local rev_dotted="${d}.${c}.${b}.${a}"

  local patterns=(
    "$dashed"
    "$rev_dashed"
    "static-$dashed"
    "ip-$dashed"
    "host-$dashed"
    "ptr-$dashed"
  )

  local lower_fqdn="${fqdn,,}"

  for p in "${patterns[@]}"; do
    if [[ "$lower_fqdn" == *"$p"* ]]; then
      return 0
    fi
  done

  # Octet embedding heuristic
  local octet_count=0
  for oct in "$a" "$b" "$c" "$d"; do
    [[ "$lower_fqdn" == *"$oct"* ]] && (( octet_count++ )) || true
  done
  [[ "$octet_count" -ge 4 ]] && return 0

  return 1
}

# ── Expand CIDR (with max cap) ────────────────────────────────
expand_cidr() {
  local cidr="$1"
  local prefix network

  prefix=$(echo "$cidr" | cut -d/ -f2)
  network=$(echo "$cidr" | cut -d/ -f1)

  if [[ "$prefix" -lt 24 ]]; then
    tee_out "  ${WARN} ${Y}Large range (/$prefix) — capping at first $MAX_IPS IPs${NC}" \
            "  ${AY}${SKIP}${ANC} Large range (/$prefix) — capping at first $MAX_IPS IPs"
  fi

  IFS='.' read -r a b c d <<< "$network"
  local base=$(( (a<<24)+(b<<16)+(c<<8)+d ))
  local count=0

  for i in $(seq "$base" $(( base + 65535 ))); do
    (( count >= MAX_IPS )) && break
    echo "$(( (i>>24)&255 )).$(( (i>>16)&255 )).$(( (i>>8)&255 )).$(( i&255 ))"
  done
}

# ── Resolve single IP (with DNS options) ──────────────────────
resolve_ip() {
  local ip="$1"
  local fqdn=""

  if [[ -n "$DNS_SERVER" ]]; then
    # Single custom/internal resolver
    fqdn=$(dig +short +time=2 +tries=1 @"$DNS_SERVER" -x "$ip" 2>/dev/null | head -1 | sed 's/\.$//')
  elif [[ "$ALL_DNS" == true ]]; then
    # Try multiple public resolvers (first valid PTR wins)
    for dns in "${PUBLIC_DNS[@]}"; do
      fqdn=$(dig +short +time=2 +tries=1 @"$dns" -x "$ip" 2>/dev/null | head -1 | sed 's/\.$//')
      [[ -n "$fqdn" ]] && break
    done
  else
    # Default: system resolver (/etc/resolv.conf)
    fqdn=$(dig +short +time=2 +tries=1 -x "$ip" 2>/dev/null | head -1 | sed 's/\.$//')
  fi

  echo "$fqdn"
}

# ── Dual output: terminal + ansi file ─────────────────────────
tee_out() {
  # $1 = terminal string (with color vars), $2 = ansi file string (with A* vars)
  echo -e "$1"
  printf "%b\n" "$2" >> "$ANSI_FILE"
}

# ── Arg parsing ───────────────────────────────────────────────
parse_args() {
  [[ $# -eq 0 ]] && usage

  while [[ $# -gt 0 ]]; do
    case "$1" in
      -i)           shift; INPUT="$1" ;;
      -o)           shift; OUTPUT_FILE="$1" ;;
      -m)           shift; MAX_IPS="$1" ;;
      -d|--dns)     shift; DNS_SERVER="$1" ;;
      --all-dns)    ALL_DNS=true ;;
      --no-color)   NO_COLOR=true ;;
      -h|--help)    usage ;;
      -v|--version) echo "FQDN Revolver v${VERSION}"; exit 0 ;;
      *)            echo -e "${R}[!] Unknown option: $1${NC}"; usage ;;
    esac
    shift
  done

  [[ -z "$INPUT" ]] && { echo -e "${R}[!] -i <target> is required${NC}"; usage; }
}

# ── Validation helpers ────────────────────────────────────────
is_ip() {
  [[ "$1" =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]
}

is_cidr() {
  [[ "$1" =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}/[0-9]{1,2}$ ]]
}

# ── Main ──────────────────────────────────────────────────────
main() {
  parse_args "$@"
  setup_colors

  need dig

  local ts; ts=$(date '+%Y%m%d_%H%M%S')
  local prefix="${OUTPUT_FILE:-fqdn_results_${ts}}"
  local TXT_FILE="${prefix}.txt"
  ANSI_FILE="${prefix}.ansi"

  # Init output files
  > "$ANSI_FILE"
  {
    echo "# FQDN Revolver v${VERSION} — Results"
    echo "# Date  : $(date)"
    echo "# Input : $INPUT"
    if [[ -n "$DNS_SERVER" ]]; then
      echo "# DNS   : $DNS_SERVER (custom)"
    elif [[ "$ALL_DNS" == true ]]; then
      echo "# DNS   : --all-dns mode (multi-resolver)"
    else
      echo "# DNS   : system resolver (/etc/resolv.conf)"
    fi
    printf "# %-6s  %-20s  %-10s  %s\n" "No." "IP Address" "Status" "Hostname"
    printf "# %s\n" "──────────────────────────────────────────────────────────────"
  } > "$TXT_FILE"

  banner

  # ── Load IPs ──────────────────────────────────────────────
  local ips=()

  tee_out "  ${C}${INFO}${NC} Loading targets from: ${W}${INPUT}${NC}" \
          "  ${AC}${INFO}${ANC} Loading targets from: ${AW}${INPUT}${ANC}"

  if [[ -f "$INPUT" ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
      line="${line//[[:space:]]/}"
      [[ -z "$line" || "$line" == \#* ]] && continue

      if is_cidr "$line"; then
        tee_out "  ${C}${INFO}${NC} Expanding CIDR ${Y}${line}${NC}" \
                "  ${AC}${INFO}${ANC} Expanding CIDR ${AY}${line}${ANC}"
        while IFS= read -r ip; do ips+=("$ip"); done < <(expand_cidr "$line")
      elif is_ip "$line"; then
        ips+=("$line")
      else
        tee_out "  ${R}${WARN} Skipping invalid target: $line${NC}" \
                "  ${AR}${SKIP}${ANC} Skipping invalid target: $line"
      fi
    done < "$INPUT"
  elif is_cidr "$INPUT"; then
    tee_out "  ${C}${INFO}${NC} Expanding CIDR ${Y}${INPUT}${NC}" \
            "  ${AC}${INFO}${ANC} Expanding CIDR ${AY}${INPUT}${ANC}"
    while IFS= read -r ip; do ips+=("$ip"); done < <(expand_cidr "$INPUT")
  elif is_ip "$INPUT"; then
    ips+=("$INPUT")
  else
    echo -e "${R}[!] Invalid input: not a file, IP, or CIDR${NC}"
    exit 1
  fi

  local total="${#ips[@]}"
  [[ "$total" -eq 0 ]] && { echo -e "${R}[!] No valid IPs loaded.${NC}"; exit 1; }

  tee_out "  ${C}${INFO}${NC} Total IPs: ${W}${BOLD}${total}${NC}" \
          "  ${AC}${INFO}${ANC} Total IPs: ${AW}${ABOLD}${total}${ANC}"
  tee_out "  ${D}Output  : ${W}${TXT_FILE}${NC}  ${D}(plain)${NC}" \
          "  ${AD}Output  : ${AW}${TXT_FILE}${ANC}  ${AD}(plain)${ANC}"
  tee_out "  ${D}          ${W}${ANSI_FILE}${NC}  ${D}(cat for colors)${NC}" \
          "  ${AD}          ${AW}${ANSI_FILE}${ANC}  ${AD}(cat for colors)${ANC}"
  echo
  printf "%b\n" "\n" >> "$ANSI_FILE"

  # ── Table header ────────────────────────────────────────────
  local header_term header_ansi divider_term divider_ansi
  header_term="  ${D}$(printf '%-6s  %-20s  %-10s  %s' 'No.' 'IP Address' 'Status' 'Hostname')${NC}"
  header_ansi="  ${AD}$(printf '%-6s  %-20s  %-10s  %s' 'No.' 'IP Address' 'Status' 'Hostname')${ANC}"
  divider_term="  ${D}──────────────────────────────────────────────────────────────${NC}"
  divider_ansi="  ${AD}──────────────────────────────────────────────────────────────${ANC}"

  tee_out "$header_term" "$header_ansi"
  tee_out "$divider_term" "$divider_ansi"

  local hits=0 misses=0 generics=0

  # ── Parallel resolve loop (ordered output) ──────────────────
  local tmp_dir; tmp_dir=$(mktemp -d)
  trap 'rm -rf "$tmp_dir"' EXIT

  for i in "${!ips[@]}"; do
    ip="${ips[$i]}"
    num=$(( i + 1 ))

    (
      fqdn=$(resolve_ip "$ip")
      status="" txt_status="" ip_color="" fqdn_display=""

      if [[ -z "$fqdn" ]]; then
        status="NO_FQDN"; txt_status="NO FQDN"; ip_color="D"; fqdn_display="—"
      elif is_generic_ptr "$ip" "$fqdn"; then
        status="GENERIC"; txt_status="GENERIC PTR"; ip_color="Y"; fqdn_display="$fqdn"
      else
        status="RESOLVED"; txt_status="RESOLVED"; ip_color="W"; fqdn_display="$fqdn"
      fi

      # Store result in index file for ordered reconstruction
      cat > "$tmp_dir/$num" <<EOF
$num|$ip|$status|$txt_status|$ip_color|$fqdn_display
EOF
    ) &

    if (( $(jobs -r | wc -l) >= CONCURRENCY )); then
      wait -n 2>/dev/null || true
    fi
  done
  wait

  # ── Reconstruct output in exact original style ──────────────
  for i in "${!ips[@]}"; do
    num=$(( i + 1 ))
    IFS='|' read -r _num ip status txt_status ip_color fqdn_display < "$tmp_dir/$num"

    local status_term status_ansi fqdn_display_term fqdn_display_ansi ip_c ip_a

    case "$status" in
      NO_FQDN)
        status_term="${R}${MISS} NO FQDN  ${NC}"
        status_ansi="${AR}${MISS} NO FQDN  ${ANC}"
        (( misses++ )) || true
        ;;
      GENERIC)
        status_term="${Y}${SKIP} GENERIC  ${NC}"
        status_ansi="${AY}${SKIP} GENERIC  ${ANC}"
        (( generics++ )) || true
        ;;
      RESOLVED)
        status_term="${G}${HIT} RESOLVED ${NC}"
        status_ansi="${AG}${HIT} RESOLVED ${ANC}"
        (( hits++ )) || true
        ;;
    esac

    # Map color codes (terminal vs ansi)
    case "$ip_color" in
      D) ip_c="$D";  ip_a="$AD";;
      Y) ip_c="$Y";  ip_a="$AY";;
      W) ip_c="$W";  ip_a="$AW";;
      *) ip_c="$D";  ip_a="$AD";;
    esac

    # FQDN color mapping
    case "$status" in
      NO_FQDN)
        fqdn_display_term="${D}—${NC}"
        fqdn_display_ansi="${AD}—${ANC}"
        ;;
      GENERIC)
        fqdn_display_term="${Y}${fqdn_display}${NC}"
        fqdn_display_ansi="${AY}${fqdn_display}${ANC}"
        ;;
      RESOLVED)
        fqdn_display_term="${G}${fqdn_display}${NC}"
        fqdn_display_ansi="${AG}${fqdn_display}${ANC}"
        ;;
    esac

    # Terminal line (same layout as before)
    printf "  %b  ${D}%4d/%-4d${NC}  %b%-20s${NC}  %b  %b%b\n" \
      "$status_term" "$num" "$total" \
      "$ip_c" "$ip" \
      "${ARROW}" "$fqdn_display_term" "${NC}"

    # ANSI file line
    printf "  %b  ${AD}%4d/%-4d${ANC}  %b%-20s${ANC}  %b  %b%b\n" \
      "$status_ansi" "$num" "$total" \
      "$ip_a" "$ip" \
      "${ARROW}" "$fqdn_display_ansi" "${ANC}" >> "$ANSI_FILE"

    # Plain TXT
    printf "%-6s  %-20s  %-12s  %s\n" \
      "${num}/${total}" "$ip" "$txt_status" "${fqdn_display:-—}" >> "$TXT_FILE"
  done

  # ── Summary (unchanged style) ───────────────────────────────
  tee_out "  ${D}──────────────────────────────────────────────────────────────${NC}" \
          "  ${AD}──────────────────────────────────────────────────────────────${ANC}"
  echo
  printf "%b\n" "" >> "$ANSI_FILE"

  tee_out "  ${BOLD}${W}Summary${NC}" "  ${ABOLD}${AW}Summary${ANC}"
  tee_out "  ${G}${HIT}  Resolved    : ${BOLD}${hits}${NC}"    "  ${AG}${HIT}  Resolved    : ${ABOLD}${hits}${ANC}"
  tee_out "  ${Y}${SKIP}  Generic PTR : ${BOLD}${generics}${NC}" "  ${AY}${SKIP}  Generic PTR : ${ABOLD}${generics}${ANC}"
  tee_out "  ${R}${MISS}  No FQDN     : ${BOLD}${misses}${NC}"  "  ${AR}${MISS}  No FQDN     : ${ABOLD}${misses}${ANC}"
  tee_out "  ${C}${INFO}  Total       : ${BOLD}${total}${NC}"   "  ${AC}${INFO}  Total       : ${ABOLD}${total}${ANC}"
  echo
  tee_out "  ${D}Plain text : ${W}${TXT_FILE}${NC}" "  ${AD}Plain text : ${AW}${TXT_FILE}${ANC}"
  tee_out "  ${D}With color : ${W}cat ${ANSI_FILE}${NC}" "  ${AD}With color : ${AW}cat ${ANSI_FILE}${ANC}"
  echo

  {
    echo "# ──────────────────────────────────────────"
    echo "# Resolved: ${hits}  |  Generic PTR: ${generics}  |  No FQDN: ${misses}  |  Total: ${total}"
  } >> "$TXT_FILE"

  {
    printf "%b\n" "  ${AC}${INFO}${ANC} Resolved: ${AG}${hits}${ANC}  Generic: ${AY}${generics}${ANC}  No FQDN: ${AR}${misses}${ANC}  Total: ${AW}${total}${ANC}"
  } >> "$ANSI_FILE"
}

main "$@"
