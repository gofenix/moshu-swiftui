#!/bin/bash
#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
simulator_id="${MOSHU_SIMULATOR_UDID:-$(python3 "$project_dir/scripts/simulator.py")}"
app_path="${1:-$project_dir/DerivedData/Build/Products/Release-iphonesimulator/Moshu.app}"
xcrun simctl bootstatus "$simulator_id" -b
xcrun simctl install "$simulator_id" "$app_path"
xcrun simctl launch "$simulator_id" com.codeword.moshu.swiftui
