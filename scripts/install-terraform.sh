#!/usr/bin/env bash
# Install standalone Terraform to ~/.local/bin (override with INSTALL_DIR).
# Usage: bash scripts/install-terraform.sh [version]
set -euo pipefail

VERSION="${1:-$(curl -fsSL https://checkpoint-api.hashicorp.com/v1/check/terraform | jq -r '.current_version')}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Invalid version: $VERSION" >&2; exit 1; }

case "$(uname -s)-$(uname -m)" in
  Linux-x86_64)  PLATFORM=linux_amd64 ;;
  Linux-aarch64) PLATFORM=linux_arm64 ;;
  Darwin-x86_64) PLATFORM=darwin_amd64 ;;
  Darwin-arm64)  PLATFORM=darwin_arm64 ;;
  *) echo "Unsupported platform: $(uname -s) $(uname -m)" >&2; exit 1 ;;
esac

INSTALL_DIR="${INSTALL_DIR:-$HOME/.local/bin}"
ZIP="terraform_${VERSION}_${PLATFORM}.zip"
BASE="https://releases.hashicorp.com/terraform/${VERSION}"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

curl -fsSL --retry 3 -o "$TMP/$ZIP" "$BASE/$ZIP"
curl -fsSL --retry 3 -o "$TMP/SHA256SUMS" "$BASE/terraform_${VERSION}_SHA256SUMS"
(cd "$TMP" && grep "  $ZIP\$" SHA256SUMS | sha256sum -c -)

mkdir -p "$INSTALL_DIR"
unzip -oq "$TMP/$ZIP" terraform -d "$INSTALL_DIR"
chmod 0755 "$INSTALL_DIR/terraform"
"$INSTALL_DIR/terraform" version
