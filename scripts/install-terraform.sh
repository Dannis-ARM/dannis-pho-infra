#!/usr/bin/env bash
# Download and install a standalone Terraform binary.
# This script only downloads from official HashiCorp endpoints and verifies
# the SHA256 checksum. It does NOT run terraform init/apply.
#
# Usage:
#   bash scripts/install-terraform.sh            # install latest stable
#   bash scripts/install-terraform.sh 1.9.8      # install a specific version
#
# Optional:
#   INSTALL_DIR=/path/to/bin bash scripts/install-terraform.sh
set -euo pipefail

INSTALL_DIR="${INSTALL_DIR:-$HOME/.local/bin}"
VERSION="${1:-}"

log() { printf '[install-terraform] %s\n' "$*"; }
die() { printf '[install-terraform] ERROR: %s\n' "$*" >&2; exit 1; }

need() {
  command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

need curl
need unzip
need sha256sum

# Resolve latest stable version from HashiCorp's public checkpoint API.
if [[ -z "$VERSION" ]]; then
  VERSION="$(curl -fsSL --max-time 15 https://checkpoint-api.hashicorp.com/v1/check/terraform \
    | sed -n 's/.*"current_version":"\([^"]*\)".*/\1/p')"
  [[ -n "$VERSION" ]] || die "could not determine latest Terraform version; pass one explicitly, e.g. 1.9.8"
fi
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "invalid version: $VERSION"

case "$(uname -s)" in
  Linux)  OS="linux" ;;
  Darwin) OS="darwin" ;;
  *)      die "unsupported OS: $(uname -s)" ;;
esac

case "$(uname -m)" in
  x86_64|amd64)  ARCH="amd64" ;;
  aarch64|arm64) ARCH="arm64" ;;
  *)             die "unsupported architecture: $(uname -m)" ;;
esac

BIN="$INSTALL_DIR/terraform"
if [[ -x "$BIN" ]]; then
  CURRENT="$("$BIN" version 2>/dev/null | sed -n 's/^Terraform v//p' | head -1 || true)"
  if [[ "$CURRENT" == "$VERSION" ]]; then
    log "Terraform v$VERSION is already installed at $BIN"
    exit 0
  fi
fi

BASE="https://releases.hashicorp.com/terraform/${VERSION}"
ZIP="terraform_${VERSION}_${OS}_${ARCH}.zip"
SUMS="terraform_${VERSION}_SHA256SUMS"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

log "Downloading Terraform v$VERSION ($OS/$ARCH)..."
curl -fL --retry 3 --max-time 300 -o "$TMP/$ZIP" "$BASE/$ZIP"
curl -fL --retry 3 --max-time 60  -o "$TMP/$SUMS" "$BASE/$SUMS"

log "Verifying SHA256 checksum..."
( cd "$TMP" && grep "  ${ZIP}\$" "$SUMS" | sha256sum -c - ) \
  || die "checksum verification failed for $ZIP"

log "Installing to $INSTALL_DIR/terraform..."
mkdir -p "$INSTALL_DIR"
unzip -oq "$TMP/$ZIP" terraform -d "$TMP"
install -m 0755 "$TMP/terraform" "$BIN"

log "Installed: $("$BIN" version | head -1)"
case ":$PATH:" in
  *":$INSTALL_DIR:"*) ;;
  *) log "Note: $INSTALL_DIR is not in your PATH. Add it or use $BIN directly." ;;
esac
