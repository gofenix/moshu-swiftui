"""Record a built UI walkthrough, starting at its first review screenshot.

Run xcodebuild build-for-testing first. Uses the booted simulator unless an
explicit MOSHU_SIMULATOR_UDID is supplied. Test and recorder stay in this process;
the recording is finalized even when the test fails.
"""
import argparse
import os
from pathlib import Path
import signal
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("appearance", choices=["light", "dark"])
    parser.add_argument("--output", default="artifacts")
    args = parser.parse_args()
    root = Path(__file__).resolve().parent.parent
    output = (root / args.output).resolve()
    output.mkdir(parents=True, exist_ok=True)
    device = os.environ.get("MOSHU_SIMULATOR_UDID") or subprocess.check_output(
        ["python3", str(root / "scripts/simulator.py")], text=True
    ).strip()
    test_name = ("testDarkTransitionReviewWalkthrough" if args.appearance == "dark"
                 else "testTransitionReviewWalkthrough")
    stem = output / args.appearance
    result_path = stem.with_suffix(".xcresult")
    video_path = output / f"{args.appearance}-transitions.mp4"
    if result_path.exists() or video_path.exists():
        parser.error("Output already exists; choose a new --output directory")
    subprocess.run(["xcrun", "simctl", "ui", device, "appearance", args.appearance], check=True)
    command = ["xcodebuild", "test-without-building", "-project", "Moshu.xcodeproj",
               "-scheme", "Moshu", "-destination", "id=" + device,
               "-derivedDataPath", "DerivedData", "-parallel-testing-enabled", "NO",
               "-resultBundlePath", str(result_path),
               "-only-testing:MoshuUITests/MoshuUITests/" + test_name]
    recorder = None
    with stem.with_suffix(".log").open("w") as test_log, \
            (output / f"{args.appearance}-record.log").open("w") as record_log:
        test = subprocess.Popen(command, cwd=root, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True)
        try:
            for line in test.stdout:
                test_log.write(line)
                test_log.flush()
                if recorder is None and "Added attachment named 't0-" in line:
                    recorder = subprocess.Popen(
                        ["xcrun", "simctl", "io", device, "recordVideo", "--codec=h264", str(video_path)],
                        stdout=record_log, stderr=subprocess.STDOUT)
            code = test.wait()
        finally:
            if test.poll() is None:
                test.terminate()
                test.wait(timeout=20)
            if recorder is not None and recorder.poll() is None:
                recorder.send_signal(signal.SIGINT)
                recorder.wait(timeout=20)
    if code == 0 and (recorder is None or recorder.returncode != 0):
        raise SystemExit("The UI test passed but recording did not complete")
    print(f"{args.appearance}: UI test exit {code}; recording: {video_path}")
    raise SystemExit(code)


if __name__ == "__main__":
    main()
