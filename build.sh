#!/bin/zsh -f
# Claude Usage Toggle build script.
#   ./build.sh                build dist/Claude-Usage-Toggle.alfredworkflow
#   ./build.sh dist <file>    build the package to another path
#   ./build.sh check          compile the Swift source (warnings fail it) and lint the plist
#   ./build.sh clean          remove dist/ and build/
set -e
cd "${0:A:h}"
# Everything the workflow needs, and nothing else.
files=(info.plist icon.png cutool cutool.swift)
case ${1:-dist} in
  dist)
    out=${2:-dist/Claude-Usage-Toggle.alfredworkflow}
    out=${out:A}
    mkdir -p "${out:h}"
    rm -f "$out"
    (cd workflow && zip -qrX "$out" $files)
    echo "Built ${out#$PWD/}"
    ;;
  check)
    mkdir -p build
    # Same flags as the launcher. If Xcode's licence hasn't been accepted, use the Command Line Tools.
    opts=(-swift-version 5 -O -o build/cutool workflow/cutool.swift)
    xcrun swiftc $opts 2>build/compile.log ||
      DEVELOPER_DIR=/Library/Developer/CommandLineTools xcrun swiftc $opts 2>build/compile.log ||
      { cat build/compile.log; exit 1; }
    if grep -q 'warning:' build/compile.log; then cat build/compile.log; echo "Fix the compiler warnings above"; exit 1; fi
    plutil -lint workflow/info.plist
    echo "Check passed"
    ;;
  clean)
    rm -rf dist build
    ;;
  *) echo "usage: ./build.sh [dist [file]|check|clean]"; exit 1 ;;
esac
