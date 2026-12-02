#!/bin/zsh
# Packages a release: build/NovaEQ-<version>.zip + its SHA-256, and writes the Homebrew cask.
#   scripts/release.sh                → zip + Casks/novaeq.rb
#   scripts/release.sh --publish      → also tags v<version>, creates the GitHub release
#                                       and commits/pushes the updated cask
set -euo pipefail
cd "${0:A:h}/.."

REPO="alessandroros/NovaEQ"
VERSION=$(cat VERSION)
ZIP="build/NovaEQ-${VERSION}.zip"

./build-app.sh
rm -f "$ZIP"
# ditto keeps the bundle structure and signature intact
ditto -c -k --keepParent build/NovaEQ.app "$ZIP"
SHA=$(shasum -a 256 "$ZIP" | cut -d' ' -f1)
echo "$ZIP  sha256=$SHA"

# The repo itself is the Homebrew tap: Casks/novaeq.rb
sed -e "s/@VERSION@/${VERSION}/g" -e "s/@SHA256@/${SHA}/g" packaging/novaeq.rb.in > Casks/novaeq.rb
echo "Cask written to Casks/novaeq.rb"

if [[ "${1:-}" == "--publish" ]]; then
  git tag -a "v${VERSION}" -m "NovaEQ ${VERSION}"
  git push origin "v${VERSION}"
  gh release create "v${VERSION}" "$ZIP" --repo "$REPO" --title "NovaEQ ${VERSION}" --notes-file CHANGELOG.md

  # the cask must point at the zip that was just uploaded
  git add Casks/novaeq.rb
  git commit -m "build(brew): update cask to ${VERSION}"
  git push
  echo "Published ${VERSION}"
fi
