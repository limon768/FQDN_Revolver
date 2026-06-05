# FQDN Revolver 🔫🌐

Fast reverse DNS & PTR analyzer for recon and pentesting.  
Supports IPs, CIDRs, files, custom resolvers, and multi-DNS mode. Outputs script-safe `.txt` and colorized `.ansi` reports.

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Bash](https://img.shields.io/badge/Bash-4+-green.svg)]()

## ✦ Features

- PTR classification: ✔ RESOLVED / ~ GENERIC PTR / ✘ NO FQDN
- Input: single IP, CIDR range, or file (IPs/CIDRs)
- DNS: system default, custom (`-d`), or multi-resolver (`--all-dns`)
- Parallel scanning with configurable concurrency
- Dual output: `.txt` (grep/awk-safe) + `.ansi` (colorized for `cat`)

## ✦ Install & Setup

```bash
git clone https://github.com/YOUR_GITHUB_USERNAME/fqdn-revolver.git && cd fqdn-revolver
chmod +x fqdn-revolver.sh

# Install dig
sudo apt-get update && sudo apt-get install -y dnsutils  # Debian/Ubuntu
sudo dnf install -y bind-utils                          # RHEL/Fedora

# Optional: symlink to run from anywhere
sudo ln -sf "$(pwd)/fqdn-revolver.sh" /usr/local/bin/fqdn-revolver
```

## ✦ Usage

```bash
Usage: fqdn-revolver -i <target> [options]

Options:
  -i <target>    IP, CIDR, or file (required)
  -o <prefix>    Output prefix (.txt and .ansi)
  -m <int>       Max IPs for large CIDRs (default: 254)
  -d <dns>       Custom DNS resolver
  --all-dns      Query multiple public resolvers; first valid PTR wins
  --no-color     Disable terminal colors
  -h, --help     Show this help
  -v, --version  Show version
```

### Examples
- Single IP: fqdn-revolver -i 8.8.8.8
- CIDR range: fqdn-revolver -i 192.168.1.0/24
- From file: fqdn-revolver -i targets.txt
- Custom resolver + prefix: fqdn-revolver -i 10.0.0.0/24 -d 8.8.8.8 -o recon_internal
- Multi-resolver mode: fqdn-revolver -i targets.txt --all-dns

## ✦ Output Format
```bash
Color-coded table in terminal and .ansi file; clean plain text in .txt:

No.     IP Address             Status       Hostname
──────────────────────────────────────────────────────────────
1/3     8.8.8.8                RESOLVED     dns.google
2/3     192.0.2.1              GENERIC PTR  1-2-0-192.example.net
3/3     198.51.100.5           NO FQDN      —
```

## ✦ Advanced / Tuning
- Concurrency controlled by CONCURRENCY in script (default 60). Increase for faster scans.
- Use -m <int> to limit IPs from large CIDRs (/16, /8, etc.).
- Use --all-dns if local DNS filters, caches, or returns inconsistent PTR records.

## ✦ Contributing
Contributions welcome:

1. Fork the repo.
2. Create a feature branch (git checkout -b feat/your-feature).
3. Commit clear changes and open a PR with a short description. For bugs/enhancements, open an issue with steps to reproduce.

## ✦ License
MIT License. See [LICENSE](LICENSE) for details.