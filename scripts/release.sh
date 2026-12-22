#!/usr/bin/env bash
# Build a signed, notarized Echo release.
#
#   scripts/release.sh 0.3.0            # archive, Developer ID export, notarize, staple, zip + dmg (+ Echo.dmg, a
#                                       #   stable-named copy for the website's releases/latest/download link)
#   scripts/release.sh 0.3.0 --publish  # …and create the GitHub release (draft) with the artifacts
#   scripts/release.sh 0.3.0 --skip-notarize   # local dry run
#
# Normally CI runs this when an echo-vX.Y.Z tag is pushed (scripts/tag-release.sh, .github/workflows/release.yml). The
# argument must match project.yml and is stamped into the app and, through MARKETING_VERSION, the bundled
# Safari extension. The release notes are the tag's message. Run it by hand only as a fallback.
#
# Signing in to Apple, either:
#   local: your Xcode account + `xcrun notarytool store-credentials echo-notary --apple-id … --team-id 8G65UZY233`
#          (archive uses project.yml Automatic + Apple Development; export uses Automatic Developer ID)
#   CI:    an App Store Connect API key: ASC_KEY_PATH, ASC_KEY_ID, ASC_ISSUER_ID
#          (imports Developer ID .p12; release.sh fetches MAC_APP_DIRECT profiles and archives with Manual
#           Developer ID so runners never mint Mac/Apple Development certificates)
# Sparkle update signature: the EdDSA private key from your keychain (`make sparkle-keys`), or SPARKLE_KEY_FILE in CI.
set -euo pipefail
REPO="${ECHO_REPOSITORY:-${GITHUB_REPOSITORY:?Set ECHO_REPOSITORY to owner/repo}}"
[[ "$(printf '%s' "$REPO" | tr '[:upper:]' '[:lower:]')" != "sinhong2011/triwarden" ]] || { echo "Configure an Echo release repository before publishing."; exit 64; }
REPO_URL="https://github.com/$REPO"
cd "$(dirname "$0")/.."

VERSION=${1:?usage: scripts/release.sh <version> [--publish] [--skip-notarize]}
shift
PUBLISH=0; NOTARIZE=1
for arg in "$@"; do
  case $arg in --publish) PUBLISH=1 ;; --skip-notarize) NOTARIZE=0 ;; *) echo "unknown option $arg"; exit 64 ;; esac
done
[[ $VERSION =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "version must look like 1.2.3"; exit 64; }
PROFILE=${NOTARY_PROFILE:-echo-notary}
# App Store Connect API key (CI, Admin access): fetches Developer ID profiles and lets notarytool submit, without an Apple ID.
# Empty arrays expand as ${A[@]+"${A[@]}"}: macOS bash 3.2 treats "${A[@]}" of an empty array as unbound under set -u.
AUTH=(); NOTARY=(--keychain-profile "$PROFILE")
if [[ -n ${ASC_KEY_PATH:-} ]]; then
  AUTH=(-authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
  NOTARY=(--key "$ASC_KEY_PATH" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID")
fi
[[ $(scripts/echo-version.sh version) == "$VERSION" ]] || { echo "Version does not match project.yml"; exit 65; }
BUILD=$(scripts/echo-version.sh build)
TAG=echo-v$VERSION
OUT=dist/$VERSION
ARCHIVE=$OUT/Echo.xcarchive
rm -rf "$OUT" && mkdir -p "$OUT"

[[ -n ${ALLOW_DIRTY:-} || -z $(git status --porcelain) ]] || { echo "working tree not clean"; exit 1; }

echo "== Generate project"
xcodegen generate -q

# Bundles embedded in Echo.app that must sign during archive/export.
# XcodeGen type: tool (CLI) cannot take a provisioning profile — Developer ID
# identity alone is enough; including .tw made archive fail with
# "tw does not support provisioning profiles".
DEVELOPER_ID_BUNDLES=(
  com.spire.echo
  com.spire.echo.autofill
  com.spire.echo.safari
  com.spire.echo.autotype
)

if [[ -n ${ASC_KEY_PATH:-} ]]; then
  # CI: prepare Developer ID profiles *before* archive, then force Manual + Developer ID
  # on the generated project. project.yml stays Automatic + Apple Development for local
  # Debug; without this, archive + -allowProvisioningUpdates mints Mac Development certs
  # on clean runners and eventually hits Apple's certificate quota.
  echo "== Prepare Developer ID profiles"
  PROFILES_TSV=$OUT/developer-id-profiles.tsv
  scripts/developer-id-profiles.py "${DEVELOPER_ID_BUNDLES[@]}" | tee "$PROFILES_TSV"
  scripts/apply-developer-id-signing.py "$PROFILES_TSV"

  PROFILES=""
  while IFS=$'\t' read -r bundle name; do
    PROFILES+="    <key>$bundle</key><string>$name</string>"$'\n'
  done < "$PROFILES_TSV"
  cat > "$OUT/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>teamID</key><string>8G65UZY233</string>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Developer ID Application</string>
  <key>provisioningProfiles</key><dict>
$PROFILES  </dict>
</dict></plist>
PLIST
else
  # Local: your Xcode account signs (and makes the profiles) automatically.
  cat > "$OUT/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>teamID</key><string>8G65UZY233</string>
  <key>signingStyle</key><string>automatic</string>
</dict></plist>
PLIST
fi

echo "== Archive $VERSION ($BUILD)"
xcodebuild -project Echo.xcodeproj -scheme Echo -configuration Release \
  -archivePath "$ARCHIVE" -allowProvisioningUpdates ${AUTH[@]+"${AUTH[@]}"} \
  MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" TW_OFFICIAL_RELEASE=YES ECHO_UPDATE_FEED="$REPO_URL/releases/latest/download/appcast.xml" archive | grep -E "error:|ARCHIVE (SUCCEEDED|FAILED)"

echo "== Export with Developer ID"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$OUT/export" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" -allowProvisioningUpdates ${AUTH[@]+"${AUTH[@]}"} | grep -E "error:|EXPORT (SUCCEEDED|FAILED)"
APP=$OUT/export/Echo.app

# Safari shows the bundled manifest.json version. scripts/build-safari-extension.sh passes MARKETING_VERSION to WXT;
# refuse to ship an app whose Safari extension reports anything else (#225).
EXT_MANIFEST=$(find "$APP/Contents/PlugIns" -path '*.appex/Contents/Resources/manifest.json' | head -1)
[[ -n $EXT_MANIFEST ]] || { echo "no Safari extension manifest.json in $APP"; exit 1; }
EXT_VERSION=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' "$EXT_MANIFEST")
[[ $EXT_VERSION == "$VERSION" ]] || { echo "the Safari extension reports $EXT_VERSION, expected $VERSION"; exit 65; }

KEY=$(/usr/libexec/PlistBuddy -c "Print :SUPublicEDKey" "$APP/Contents/Info.plist" 2>/dev/null || true)
[[ -n $KEY ]] || { echo "SUPublicEDKey is empty: run 'make sparkle-keys' once and commit project.yml"; exit 1; }

echo "== Verify signature"
codesign --verify --deep --strict --verbose=2 "$APP" 2>&1 | tail -2
codesign -dv "$APP" 2>&1 | grep -E "Authority=Developer ID Application|TeamIdentifier"

ZIP=$OUT/Echo-$VERSION.zip
DMG=$OUT/Echo-$VERSION.dmg
if [[ $NOTARIZE == 1 ]]; then
  echo "== Notarize (profile $PROFILE)"
  ditto -c -k --keepParent "$APP" "$OUT/notarize.zip"
  xcrun notarytool submit "$OUT/notarize.zip" "${NOTARY[@]}" --wait
  xcrun stapler staple "$APP"
  spctl --assess --type execute --verbose "$APP"
fi

echo "== Package"
ditto -c -k --keepParent "$APP" "$ZIP"
# Styled window: background, icon positions and volume icon from scripts/dmg-settings.py (Design/DMG/generate.py).
command -v dmgbuild >/dev/null || { echo "dmgbuild not found: pipx install dmgbuild (or uv tool install dmgbuild)"; exit 1; }
dmgbuild -s scripts/dmg-settings.py -D app="$APP" "Echo $VERSION" "$DMG" 2>&1 | grep -v "is deprecated" || true
[[ -f $DMG ]] || { echo "dmgbuild failed"; exit 1; }
if [[ $NOTARIZE == 1 ]]; then
  xcrun notarytool submit "$DMG" "${NOTARY[@]}" --wait
  xcrun stapler staple "$DMG"
fi
SHA=$(shasum -a 256 "$DMG" | cut -d' ' -f1)
# The same DMG under a name that never changes, so the website can link
# $REPO_URL/releases/latest/download/Echo.dmg for "the newest version".
LATEST_DMG=$OUT/Echo.dmg
cp "$DMG" "$LATEST_DMG"

echo "== Homebrew cask"
cat > "$OUT/echo.rb" <<CASK
cask "echo" do
  version "$VERSION"
  sha256 "$SHA"

  url "$REPO_URL/releases/download/echo-v#{version}/Echo-#{version}.dmg"
  name "Echo"
  desc "Native macOS client for Vaultwarden and Bitwarden"
  homepage "$REPO_URL"

  depends_on macos: :tahoe

  app "Echo.app"
  binary "#{appdir}/Echo.app/Contents/MacOS/tw"

  zap trash: [
    "~/Library/Group Containers/8G65UZY233.com.spire.echo",
    "~/Library/Containers/com.spire.echo",
  ]
end
CASK

echo "== Sparkle appcast"
# Signs the zip with the EdDSA key and writes appcast.xml pointing at this release's download.
SPARKLE_BIN=${SPARKLE_BIN:-$(find build/SourcePackages/artifacts ~/Library/Developer/Xcode/DerivedData -path "*sparkle/Sparkle/bin" -type d 2>/dev/null | head -1)}
[[ -x $SPARKLE_BIN/generate_appcast ]] || { echo "Sparkle tools not found; build once (make build) or set SPARKLE_BIN"; exit 1; }
FEED=$OUT/feed && mkdir -p "$FEED" && cp "$ZIP" "$FEED/"
# What's new: the annotated tag's message (scripts/tag-release.sh), less its "Echo X.Y.Z" first line. Without
# one (a local try, or a release before v0.11.0) the notes are written from the log since the previous tag.
NOTES=$OUT/notes.md
if [[ $(git cat-file -t "refs/tags/$TAG" 2>/dev/null) == tag ]]; then
  git for-each-ref --format='%(contents:body)' "refs/tags/$TAG" > "$NOTES"
else
  python3 scripts/release-notes.py changelog "$VERSION" < CHANGELOG.md > "$NOTES"
fi
# The update window's copy, as HTML named like the zip so generate_appcast embeds it in the appcast item.
python3 scripts/release-notes.py html "$NOTES" > "$FEED/Echo-$VERSION.html"
KEY_ARGS=(); [[ -n ${SPARKLE_KEY_FILE:-} ]] && KEY_ARGS=(--ed-key-file "$SPARKLE_KEY_FILE")
"$SPARKLE_BIN/generate_appcast" ${KEY_ARGS[@]+"${KEY_ARGS[@]}"} --maximum-deltas 0 \
  --download-url-prefix "$REPO_URL/releases/download/$TAG/" \
  --full-release-notes-url "$REPO_URL/releases/tag/$TAG" \
  --link "$REPO_URL" "$FEED"
cp "$FEED/appcast.xml" "$OUT/appcast.xml"
grep -q 'sparkle:edSignature' "$OUT/appcast.xml" || { echo "appcast is not signed"; exit 1; }

if [[ $PUBLISH == 1 ]]; then
  [[ $NOTARIZE == 1 ]] || { echo "refusing to publish an un-notarized build"; exit 1; }
  ASSETS=("$DMG" "$LATEST_DMG" "$ZIP" "$OUT/appcast.xml" "$OUT/echo.rb")
  if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
    echo "== Upload to release $TAG"   # a rebuild of a published release
    gh release upload "$TAG" --repo "$REPO" "${ASSETS[@]}" --clobber
  else
    # Created with its files in one step, so /releases/latest never points at a release without the DMG or appcast.
    echo "== GitHub release $TAG"
    # The page: the tag's notes, GitHub's list of pull requests, and how to install (scripts/release-page.sh).
    scripts/release-page.sh "$VERSION" "$NOTES" > "$OUT/release.md"
    gh release create "$TAG" --repo "$REPO" "${ASSETS[@]}" --verify-tag --title "Echo $VERSION" --notes-file "$OUT/release.md"
  fi
fi

echo
echo "Done: $OUT"
ls -lh "$OUT" | grep -E "\.(dmg|zip|rb|xml)$"
echo "sha256 $SHA"
