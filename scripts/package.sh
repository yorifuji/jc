#!/bin/bash
set -euo pipefail

case "${1:-}" in
  --check|--release) ;;
  *) echo "Usage: $0 --check | --release" >&2; exit 1 ;;
esac

work=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/junction.XXXXXXXX")
keychain="$work/signing.keychain-db"
cleanup() {
  if [[ -f $keychain ]]; then security delete-keychain "$keychain"; fi
  rm -rf "$work"
}
trap cleanup EXIT
mkdir "$work/disk" "$work/apps"
products=${2:-build/DerivedData/Build/Products/Release}
dispatcher="$work/apps/Junction.app"
menu="$work/apps/Junction Menu.app"
ditto "$products/Junction.app" "$dispatcher"
ditto "$products/Junction Menu.app" "$menu"
version=$(plutil -extract CFBundleShortVersionString raw "$dispatcher/Contents/Info.plist")
build=$(plutil -extract CFBundleVersion raw "$dispatcher/Contents/Info.plist")
if [[ $version != "$(plutil -extract CFBundleShortVersionString raw "$menu/Contents/Info.plist")" ||
      $build != "$(plutil -extract CFBundleVersion raw "$menu/Contents/Info.plist")" ]]; then
  echo "The app versions or build numbers do not match." >&2
  exit 1
fi

pkg="$work/disk/Junction.pkg"
dmg="$work/Junction.dmg"
package_id=dev.yorifuji.junction.pkg
package=(productbuild --distribution "$work/Distribution.xml" --package-path "$work")

if [[ $1 == --release ]]; then
  tag=$(git tag --list "v$version")
  if [[ -n $tag ]]; then
    echo "Tag v$version already exists." >&2
    exit 1
  fi
  for name in DEVELOPER_ID_P12_BASE64 DEVELOPER_ID_PASSWORD ASC_KEY_ID ASC_ISSUER_ID ASC_PRIVATE_KEY; do
    if [[ -z ${!name:-} ]]; then
      echo "The GitHub Actions secret $name is not set." >&2
      exit 1
    fi
  done

  password=$(openssl rand -hex 32)
  security create-keychain -p "$password" "$keychain"
  security unlock-keychain -p "$password" "$keychain"
  printf %s "$DEVELOPER_ID_P12_BASE64" | base64 -D > "$work/signing.p12"
  security import "$work/signing.p12" -k "$keychain" -P "$DEVELOPER_ID_PASSWORD" \
    -x -T /usr/bin/codesign -T /usr/bin/productbuild
  security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$keychain" >/dev/null

  # Add the temporary signing keychain to the search list on disposable runners only.
  if [[ ${RUNNER_ENVIRONMENT:-} == github-hosted ]]; then
    security list-keychains -d user -s "$keychain"
  fi
  identities=$(security find-identity -v -p basic "$keychain")
  signing=(--keychain "$keychain" --timestamp)
  application=$(awk -F'"' '/"Developer ID Application: / {print $2}' <<< "$identities")
  installer=$(awk -F'"' '/"Developer ID Installer: / {print $2}' <<< "$identities")
  if [[ $application == *$'\n'* || $installer == *$'\n'* ]]; then
    echo "Could not select a single pair of Developer ID signing certificates." >&2
    exit 1
  fi
  if [[ -z $application || -z $installer || ${application##* } != "${installer##* }" ]]; then
    echo "A matching Developer ID Application and Developer ID Installer certificate and private key from the same team are required." >&2
    exit 1
  fi
  for app in "$dispatcher" "$menu"; do
    codesign --force --sign "$application" "${signing[@]}" --options runtime "$app"
  done
  package+=(--sign "$installer" "${signing[@]}")
fi

codesign --verify --strict "$dispatcher" "$menu"
# Install to /Applications so a different copy in the build folder cannot be updated accidentally.
pkgbuild --analyze --root "$work/apps" "$work/apps.plist"
for index in 0 1; do
  plutil -replace "$index.BundleIsRelocatable" -bool false "$work/apps.plist"
done
pkgbuild --root "$work/apps" --component-plist "$work/apps.plist" --install-location /Applications \
  --identifier "$package_id" --version "$version" --scripts scripts/pkg "$work/Junction.pkg"
minimum=$(plutil -extract LSMinimumSystemVersion raw "$dispatcher/Contents/Info.plist")
cat > "$work/Distribution.xml" <<XML
<installer-gui-script minSpecVersion="2">
  <title>Junction</title>
  <options customize="never" require-scripts="false" hostArchitectures="arm64"/>
  <volume-check>
    <allowed-os-versions><os-version min="$minimum"/></allowed-os-versions>
  </volume-check>
  <choices-outline><line choice="junction"/></choices-outline>
  <choice id="junction" visible="false"><pkg-ref id="$package_id"/></choice>
  <pkg-ref id="$package_id" version="$version">Junction.pkg</pkg-ref>
  <pkg-ref id="$package_id">
    <must-close>
      <app id="dev.yorifuji.junction"/>
      <app id="dev.yorifuji.junction.menu"/>
    </must-close>
  </pkg-ref>
</installer-gui-script>
XML
"${package[@]}" "$pkg"

pkgutil --expand "$pkg" "$work/expanded"
xmllint --xpath '/pkg-info/scripts/postinstall' "$work/expanded/Junction.pkg/PackageInfo" >/dev/null

# Verify the PKG shutdown targets against the bundle IDs of both included apps.
for app in "$dispatcher" "$menu"; do
  id=$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")
  if ! xmllint --xpath "/installer-gui-script/pkg-ref[@id='$package_id']/must-close/app[@id='$id']" \
    "$work/expanded/Distribution" >/dev/null; then
    echo "Bundle ID $id is missing from the PKG must-close list." >&2
    exit 1
  fi
done
if [[ $1 == --release ]]; then
  pkgutil --check-signature "$pkg"
fi

hdiutil create -quiet -volname Junction -srcfolder "$work/disk" -format UDZO "$dmg"
hdiutil verify -quiet "$dmg"
if [[ $1 == --check ]]; then
  echo "Verified the Junction $version ($build) package. Nothing was published."
  exit 0
fi

codesign --keychain "$keychain" --sign "$application" --timestamp --identifier dev.yorifuji.junction.dmg "$dmg"
codesign --verify --strict "$dmg"
printf '%s\n' "$ASC_PRIVATE_KEY" > "$work/AuthKey.p8"
xcrun notarytool submit "$dmg" --key "$work/AuthKey.p8" --key-id "$ASC_KEY_ID" \
  --issuer "$ASC_ISSUER_ID" --wait --output-format json | tee "$work/notary.json"
if [[ $(plutil -extract status raw "$work/notary.json") != Accepted ]]; then
  echo "Apple did not accept the notarization request." >&2
  exit 1
fi
xcrun stapler staple "$dmg"
xcrun stapler validate "$dmg"
mv "$dmg" build/
echo "version=$version" >> "${GITHUB_OUTPUT:-/dev/stdout}"
