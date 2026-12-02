#!/bin/zsh
# Packages a release: build/NovaEQ-<version>.zip + its SHA-256, and writes the Homebrew cask.
#   scripts/release.sh                → zip + dist/novaeq.rb
#   scripts/release.sh --publish      → also tags v<version>, creates the GitHub release
#                                       and updates the cask in the homebrew-tap repo
set -euo pipefail
cd "${0:A:h}/.."

REPO="alessandroros/NovaEQ"
TAP_REPO="alessandroros/homebrew-tap"
VERSION=$(cat VERSION)
ZIP="build/NovaEQ-${VERSION}.zip"

./build-app.sh
rm -f "$ZIP"
# ditto keeps the bundle structure and signature intact
ditto -c -k --keepParent build/NovaEQ.app "$ZIP"
SHA=$(shasum -a 256 "$ZIP" | cut -d' ' -f1)
echo "$ZIP  sha256=$SHA"

mkdir -p dist
sed -e "s/@VERSION@/${VERSION}/g" -e "s/@SHA256@/${SHA}/g" packaging/novaeq.rb.in > dist/novaeq.rb
echo "Cask written to dist/novaeq.rb"

if [[ "${1:-}" == "--publish" ]]; then
  git tag -a "v${VERSION}" -m "NovaEQ ${VERSION}"
  git push origin "v${VERSION}"
  gh release create "v${VERSION}" "$ZIP" --repo "$REPO" --title "NovaEQ ${VERSION}" --notes-file CHANGELOG.md

  TAP_DIR=$(mktemp -d)
  gh repo clone "$TAP_REPO" "$TAP_DIR"
  mkdir -p "$TAP_DIR/Casks"
  cp dist/novaeq.rb "$TAP_DIR/Casks/novaeq.rb"
  git -C "$TAP_DIR" add Casks/novaeq.rb
  git -C "$TAP_DIR" commit -m "feat(novaeq): update to ${VERSION}"
  git -C "$TAP_DIR" push
  echo "Published ${VERSION}"
fi
