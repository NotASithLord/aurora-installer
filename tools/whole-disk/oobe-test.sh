#!/bin/bash
# Out-of-box installation, proven on a disk image without a Mac: the planner's
# checks (Tests/OutOfBoxCheck.swift), then oobe-image-test.py, which walks the
# whole flow on the J473's factory table with aurora-fresh-install doing the
# disk stage and oobe-status-tool reading each stage as `aura oobe-install
# status` does.
#   oobe-test.sh OUT [GPT]   (GPT: j473, the default, or a file with LBA 1-5)
# Needs docker (swift:6.2), python3, sfdisk and mkfs.vfat.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
rec=$here/../../macOS/Recovery
out=$(mkdir -p "$1" && cd "$1" && pwd)
gpt=${2:-j473}
docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$rec":/src:ro -v "$out":/out -w /src swift:6.2 bash -c '
set -e
s="Sources/MacOSRemoval.swift Sources/FreshWholeDisk.swift Sources/OutOfBox.swift"
swiftc $s Tests/OutOfBoxCheck.swift -o /out/oobe-check && /out/oobe-check
swiftc -O -parse-as-library -static-stdlib $s Sources/FreshWholeDiskInstall.swift Sources/OutOfBoxInstall.swift Tools/OutOfBoxStatusTool.swift -o /out/oobe-status-tool
swiftc -O -parse-as-library -static-stdlib -D FRESH_WHOLE_DISK_TEST $s Sources/FreshWholeDiskInstall.swift Tools/FreshWholeDiskInstallTool.swift -o /out/aurora-fresh-install-test'
python3 -I "$here/oobe-image-test.py" "$out/oobe-status-tool" "$out/aurora-fresh-install-test" "$gpt" "$out/oobe"
rm -rf "$out/oobe"
