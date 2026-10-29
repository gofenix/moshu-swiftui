#!/bin/bash
#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
simulator_id="${MOSHU_SIMULATOR_UDID:-$(python3 "$project_dir/scripts/simulator.py")}"
xcrun simctl bootstatus "$simulator_id" -b
xcodebuild -project "$project_dir/Moshu.xcodeproj" -scheme Moshu -configuration Release \
  -destination "id=$simulator_id" -derivedDataPath "$project_dir/DerivedData" \
  CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES ONLY_ACTIVE_ARCH=YES build
mkdir -p "$project_dir/dist"
ditto -c -k --keepParent "$project_dir/DerivedData/Build/Products/Release-iphonesimulator/Moshu.app" "$project_dir/dist/Moshu-iPhone-Simulator.zip"
echo "Built Simulator app: $project_dir/dist/Moshu-iPhone-Simulator.zip"
