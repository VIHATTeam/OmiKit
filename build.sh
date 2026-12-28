# Release OmiKit: ./build.sh <version>
# CocoaPods Trunk is read-only since 2026-12-02, so a release is a git tag:
# SPM (Package.swift) and CocoaPods `:git => ..., :tag => <version>` both read it.
# Pushing a podspec version change to main triggers .github/workflows/release.yml,
# which creates the tag and the GitHub Release.
set -e
VERSION="${1:?usage: ./build.sh <version>}"

# Pods installed via :git/:tag read OmiKit.podspec at the tag, so its version must match.
if ! grep -qE "s\.version[[:space:]]*=[[:space:]]*'$VERSION'" OmiKit.podspec; then
	echo "OmiKit.podspec version is not $VERSION — update it and commit first."
	exit 1
fi

git push origin main
echo "Pushed OmiKit $VERSION. GitHub Actions creates tag + release:"
echo "https://github.com/VIHATTeam/OmiKit/actions"
