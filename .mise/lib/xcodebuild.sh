# Sourced by the tasks that build. Uses Xcode's PATH: with another one, going back and forth between
# Xcode and the command line links every target again, and compiles some of them again.
xcode_path=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
xcodebuild() { env PATH="$xcode_path" xcodebuild "$@"; }
sweetpad() { env PATH="$xcode_path" "$(type -P sweetpad)" "$@"; }
