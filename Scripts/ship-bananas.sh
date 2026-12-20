#!/bin/zsh
# Sign a Bananas.zip for Sparkle, publish it on bananas-releases, and
# update the public download page (version + minimum macOS).
#
# Usage:
#   Scripts/ship-bananas.sh
#   Scripts/ship-bananas.sh /path/to/Bananas.zip
#
# Default zip: ~/Desktop/dev/bananas-releases/Bananas.zip
# The zip must already be Developer ID signed, notarized, and stapled.

set -euo pipefail

ZIP="${1:-$HOME/Desktop/dev/bananas-releases/Bananas.zip}"
STAGE="$HOME/Desktop/bananas-releases"
SITE_REPO="$HOME/Desktop/dev/gibbyfresh"
SITE="$SITE_REPO/public/bananas/index.html"
GH_REPO="tomgibb/bananas-releases"
PREFIX="https://github.com/${GH_REPO}/releases/latest/download/"
TOOLS="/tmp/sparkle-tools/bin"

if [[ ! -f "$ZIP" ]]; then
  echo "No zip at $ZIP" >&2
  exit 1
fi
if [[ ! -f "$SITE" ]]; then
  echo "No site page at $SITE" >&2
  exit 1
fi

if [[ ! -x "$TOOLS/generate_appcast" ]]; then
  echo "Downloading Sparkle 2.9.6 tools…"
  tmp="$(mktemp -d)"
  curl -fsSL -o "$tmp/sparkle.tar.xz" \
    "https://github.com/sparkle-project/Sparkle/releases/download/2.9.6/Sparkle-2.9.6.tar.xz"
  tar -xJf "$tmp/sparkle.tar.xz" -C "$tmp"
  mkdir -p "$TOOLS"
  find "$tmp/bin" -maxdepth 1 -type f -exec cp {} "$TOOLS/" \;
  chmod +x "$TOOLS/"*
  rm -rf "$tmp"
fi

mkdir -p "$STAGE"
cp "$ZIP" "$STAGE/Bananas.zip"
rm -f "$STAGE/appcast.xml"

echo "Signing appcast (Keychain may ask for the Sparkle key)…"
"$TOOLS/generate_appcast" --download-url-prefix "$PREFIX" "$STAGE"

eval "$(python3 - "$STAGE/appcast.xml" <<'PY'
import sys, xml.etree.ElementTree as ET
ns = {"sparkle": "http://www.andymatuschak.org/xml-namespaces/sparkle"}
root = ET.parse(sys.argv[1]).getroot()
item = root.find("./channel/item")
if item is None:
    raise SystemExit("appcast has no item")
def text(tag):
    el = item.find(f"sparkle:{tag}", ns)
    return (el.text or "").strip() if el is not None else ""
short = text("shortVersionString")
build = text("version")
macos = text("minimumSystemVersion")
if not short or not build or not macos:
    raise SystemExit(f"appcast missing version fields: {short!r} {build!r} {macos!r}")
print(f"SHORT={short}")
print(f"BUILD={build}")
print(f"MACOS={macos}")
PY
)"

python3 - "$SITE" "$SHORT" "$MACOS" <<'PY'
import sys, pathlib, re
path, version, macos = sys.argv[1:]
html = pathlib.Path(path).read_text()
updated, n1 = re.subn(
    r'(<span id="bananas-version">)[^<]*(</span>)',
    rf"\g<1>{version}\2",
    html,
    count=1,
)
updated, n2 = re.subn(
    r'(<span id="bananas-macos">)[^<]*(</span>)',
    rf"\g<1>{macos}\2",
    updated,
    count=1,
)
if n1 != 1 or n2 != 1:
    raise SystemExit("site is missing bananas-version or bananas-macos markers")
pathlib.Path(path).write_text(updated)
print(f"Site set to {version}, macOS {macos}")
PY

TAG="v${SHORT}"
if gh release view "$TAG" -R "$GH_REPO" >/dev/null 2>&1; then
  gh release upload "$TAG" \
    "$STAGE/Bananas.zip" \
    "$STAGE/appcast.xml" \
    --clobber \
    -R "$GH_REPO"
else
  gh release create "$TAG" \
    "$STAGE/Bananas.zip" \
    "$STAGE/appcast.xml" \
    --repo "$GH_REPO" \
    --title "Bananas ${SHORT}" \
    --latest \
    --notes "Bananas ${SHORT} (${BUILD}). Requires macOS ${MACOS}."
fi

git -C "$SITE_REPO" add public/bananas/index.html
if git -C "$SITE_REPO" diff --cached --quiet; then
  echo "Site already matched ${SHORT} / macOS ${MACOS}."
else
  git -C "$SITE_REPO" commit -m "Bananas ${SHORT} requires macOS ${MACOS}."
  git -C "$SITE_REPO" push
fi

echo "Published ${TAG} build ${BUILD} (macOS ${MACOS}+)"
echo "${PREFIX}Bananas.zip"
