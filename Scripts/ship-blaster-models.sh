#!/bin/zsh
# Package Banana Blaster's 3D models into BananaBlasterModels.zip and upload
# it to a dedicated GitHub release tag on tomgibb/bananas-releases.
#
# Usage:
#   Scripts/ship-blaster-models.sh              # zip + upload to GitHub Releases
#   Scripts/ship-blaster-models.sh --zip-only   # zip + verify locally (no upload)

set -euo pipefail

ZIP_ONLY=0
if [[ "${1:-}" == "--zip-only" ]]; then
  ZIP_ONLY=1
elif [[ -n "${1:-}" ]]; then
  echo "Usage: $0 [--zip-only]" >&2
  exit 1
fi

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODEL_DIR="$REPO_ROOT/Packages/BananaBlaster/ModelPack"
STORE_SWIFT="$REPO_ROOT/Packages/BananaBlaster/Sources/BananaBlaster/Scene/ModelAssetStore.swift"
GH_REPO="tomgibb/bananas-releases"
ARCHIVE_NAME="BananaBlasterModels.zip"

if [[ ! -d "$MODEL_DIR" ]]; then
  echo "No ModelPack directory at $MODEL_DIR" >&2
  exit 1
fi

VERSION="$(python3 - "$STORE_SWIFT" <<'PY'
import pathlib, re, sys
text = pathlib.Path(sys.argv[1]).read_text()
m = re.search(r'static\s+let\s+packVersion\s*=\s*"([^"]+)"', text)
if not m:
    raise SystemExit("Could not find packVersion in ModelAssetStore.swift")
print(m.group(1))
PY
)"

TAG="bananablaster-models-${VERSION}"
STAGE="${TMPDIR:-/tmp}/bananablaster-models-${VERSION}"
OUT_ZIP="$STAGE/$ARCHIVE_NAME"

rm -rf "$STAGE"
mkdir -p "$STAGE"

echo "Packaging $MODEL_DIR -> $OUT_ZIP ..."
(
  cd "$MODEL_DIR"
  zip -r -X -q "$OUT_ZIP" . \
    -x '*.DS_Store' '*/.DS_Store' '*.gitkeep' '*/.gitkeep' '__MACOSX/*'
)

# Verify required sentinel entries exist at archive root.
python3 - "$OUT_ZIP" <<'PY'
import sys, zipfile
required = [
    "TankModel/bananaBlaster.usdz",
    "EnemyModels/apple.usdz",
    "Pickups/pill.usdz",
    "OnFoot/spaceman.usdz",
    "Projectiles/banana_shot.usdz",
]
with zipfile.ZipFile(sys.argv[1]) as zf:
    names = set(zf.namelist())
    missing = [r for r in required if r not in names]
    if missing:
        raise SystemExit(f"Archive missing required files: {missing}")
    files = [i for i in zf.infolist() if not i.is_dir()]
    raw = sum(i.file_size for i in files)
    comp = sum(i.compress_size for i in files)
    print(f"Verified {len(files)} files: {raw/1e6:.1f} MB raw -> {comp/1e6:.1f} MB zipped")
PY

shasum -a 256 "$OUT_ZIP"

if [[ "$ZIP_ONLY" -eq 1 ]]; then
  echo "Zip-only mode complete: $OUT_ZIP"
  exit 0
fi

# IMPORTANT: --latest=false keeps releases/latest pointing at Bananas.zip + appcast.xml for Sparkle.
if gh release view "$TAG" -R "$GH_REPO" >/dev/null 2>&1; then
  gh release upload "$TAG" \
    "$OUT_ZIP" \
    --clobber \
    -R "$GH_REPO"
else
  gh release create "$TAG" \
    "$OUT_ZIP" \
    --repo "$GH_REPO" \
    --title "Banana Blaster Models ${VERSION}" \
    --latest=false \
    --notes "On-demand 3D model pack (${VERSION}) for Banana Blaster. Downloaded automatically on first launch of the game."
fi

echo "Published ${TAG}:"
echo "https://github.com/${GH_REPO}/releases/download/${TAG}/${ARCHIVE_NAME}"
