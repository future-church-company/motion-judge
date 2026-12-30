#!/bin/sh
# Everything: the types, the planted faults, the stored findings, `compare` and `record` from the outside, watching, and the linter.
# Needs ffmpeg and, on Linux, Clang 16 or newer. Run it on Linux and on a Mac before merging what could differ between them.
set -eu
cd "$(dirname "$0")"
./build.sh
blood check
blood test
echo "--- planted faults"; out/motion-judge --selftest
echo "--- stored findings"; out/motion-judge --selftest expected
echo "--- comparing pages, recording a drag"; tests/compare.sh
echo "--- watching live screens"; tests/watch.sh
blood lint
echo "all is well"
