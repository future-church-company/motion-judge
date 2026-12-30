#!/bin/bash
# Makes a release on our own machines, from a Mac with Apple silicon:   LINUX="<command>" ./release.sh v2.3.0
#   It tests and builds the tagged commit on both systems, checks that each program says that version, writes SHA256SUMS.txt, and makes the
#   GitHub release. Push the tag first. With DRY=1 it stops before the release, leaves the files in dist/, and takes any commit for the tag.
#   LINUX runs a command on Linux x86-64: it gets this repository as a tar on stdin and the command as its arguments, and gives dist/ back as
#   a tar on stdout. That machine needs Blood, Clang and ffmpeg.
# ./release.sh pack [v2.3.0]: only this system's part. Tests, builds, and leaves dist/motion-judge-<system>.tar.gz.
set -euo pipefail
cd "$(dirname "$0")"
repo=future-church-company/motion-judge

if [ "${1:-}" = pack ]; then
    case "$(uname -sm)" in
        "Linux x86_64") system=linux-x86_64 ;;
        "Darwin arm64") system=macos-arm64 ;;
        *) echo "release.sh: no release is made for $(uname -sm)" >&2; exit 2 ;;
    esac
    ./test.sh
    said=$(out/motion-judge --version)
    [ -z "${2:-}" ] || [ "$said" = "motion-judge ${2#v}" ] || { echo "release.sh: the program says \"$said\", and the tag is $2" >&2; exit 1; }
    mkdir -p dist; COPYFILE_DISABLE=1 tar czf "dist/motion-judge-$system.tar.gz" LICENSE README.md -C out motion-judge
    exit 0
fi

tag=${1:?which tag, as v2.3.0}
: "${LINUX:?a command that runs its arguments on Linux (see the top of this file)}"
if [ -n "${DRY:-}" ]; then commit=$(git rev-parse HEAD); else
    git fetch -q origin "refs/tags/$tag:refs/tags/$tag" || { echo "release.sh: push the tag $tag first" >&2; exit 1; }
    commit=$(git rev-parse "$tag^{commit}")
    ! gh release view "$tag" -R "$repo" >/dev/null 2>&1 || { echo "release.sh: $tag is released already" >&2; exit 1; }
fi
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
mkdir "$work/mac" "$work/linux"; git archive "$commit" | tar xf - -C "$work/mac"
# both at the same time
git archive "$commit" | $LINUX ./release.sh pack "$tag" >"$work/linux.tar" 2>"$work/linux.log" & linux=$!
failed=0
"$work/mac/release.sh" pack "$tag" >"$work/mac.log" 2>&1 || { failed=1; echo "FAILED on the Mac:"; tail -40 "$work/mac.log"; }
wait $linux || { failed=1; echo "FAILED on Linux:"; tail -40 "$work/linux.log"; }
[ $failed = 0 ] || exit 1
tar xf "$work/linux.tar" -C "$work/linux"

rm -rf dist; mkdir dist
cp "$work/mac/dist/motion-judge-macos-arm64.tar.gz" "$work/linux/dist/motion-judge-linux-x86_64.tar.gz" dist/
(cd dist && shasum -a 256 *.tar.gz >SHA256SUMS.txt && cat SHA256SUMS.txt)
[ -z "${DRY:-}" ] || { echo "dry run: dist/ is what $tag would hold"; exit 0; }
gh release create "$tag" dist/* -R "$repo" --verify-tag --title "$tag" --generate-notes
