# Sourced by the release tasks. Archives the production app into .archives/<version>-<build>.
# The build number goes up by one with every upload, across versions. Each upload is tagged
# v<version>+<build>, so the next one is the highest tagged build plus one.
source .mise/lib/xcodebuild.sh

version="$(sed -n 's/^MARKETING_VERSION = //p' Configuration/Version.xcconfig)"
last_build="$(jj tag list -T 'name ++ "\n"' 'glob:v*+*' | sed 's/.*+//' | grep -E '^[0-9]+$' | sort -n | tail -1 || true)"
build=$((${last_build:-0} + 1))
output=".archives/$version-$build"

archive() {
  echo "Archiving Recipes $version ($build)"
  xcodebuild \
    -project Recipes.xcodeproj \
    -scheme Recipes \
    -configuration Release \
    -destination 'generic/platform=iOS' \
    -skipMacroValidation \
    -allowProvisioningUpdates \
    -archivePath "$output/Recipes.xcarchive" \
    CURRENT_PROJECT_VERSION="$build" \
    archive | xcbeautify
}

export_archive() {
  xcodebuild \
    -exportArchive \
    -archivePath "$output/Recipes.xcarchive" \
    -exportOptionsPlist "$1" \
    -exportPath "$output" \
    -allowProvisioningUpdates | xcbeautify
}
