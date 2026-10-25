#!/bin/bash
#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
simulator_id="${MOSHU_SIMULATOR_UDID:-$(python3 "$project_dir/scripts/simulator.py")}"
swift test --package-path "$project_dir/Core"
xcrun simctl bootstatus "$simulator_id" -b
xcodebuild -project "$project_dir/Moshu.xcodeproj" -scheme Moshu -configuration Debug \
  -destination "id=$simulator_id" -derivedDataPath "$project_dir/DerivedData" \
  CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES test
