# Sourced by the release tasks. Archives the production app into .archives/<version>-<build>.
# The build number is the UTC time, so it always increases and never has to be committed.
version="$(sed -n 's/^MARKETING_VERSION = //p' Configuration/Version.xcconfig)"
build="$(date -u +%Y%m%d%H%M)"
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
