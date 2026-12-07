"""Export explicitly named XCUITest screenshots from Fastlane result bundles."""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
from tempfile import TemporaryDirectory


def export_screenshots(results: Path, output: Path) -> None:
    output.mkdir(parents=True, exist_ok=True)
    for bundle in sorted(results.glob("*.xcresult")):
        with TemporaryDirectory() as temporary_directory:
            exported = Path(temporary_directory)
            subprocess.run(
                ["xcrun", "xcresulttool", "export", "attachments",
                 "--path", str(bundle), "--output-path", str(exported)],
                check=True,
            )
            for test in json.loads((exported / "manifest.json").read_text()):
                for attachment in test["attachments"]:
                    name = attachment.get("suggestedHumanReadableName", "")
                    # Xcode can append the attachment index and UUID before the extension.
                    stem = Path(name).stem
                    stem = re.sub(r"_[0-9]+_[0-9a-fA-F-]+$", "", stem)
                    match = re.fullmatch(r"ui-screenshot-([a-z0-9-]+)", stem)
                    source = exported / attachment["exportedFileName"]
                    if not match or source.suffix.lower() != ".png":
                        continue
                    destination = output / f"{match[1]}.png"
                    if destination.exists():
                        raise ValueError(f"Duplicate screenshot name: {destination.name}")
                    shutil.copyfile(source, destination)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("results", type=Path, help="Directory containing .xcresult bundles")
    parser.add_argument("output", type=Path, help="Directory for named PNGs")
    arguments = parser.parse_args()
    export_screenshots(arguments.results, arguments.output)
