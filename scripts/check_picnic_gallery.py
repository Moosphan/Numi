"""Export and validate the NumiUITests/testPicnicPaletteGallery attachments (Xcode 15+)."""
import argparse
import itertools
import json
from pathlib import Path
import subprocess
import tempfile


def objects(tree, key):
    if isinstance(tree, dict):
        if key in tree:
            yield tree
        for value in tree.values():
            yield from objects(value, key)
    elif isinstance(tree, list):
        for item in tree:
            yield from objects(item, key)


def export(bundle, output):
    major = int(subprocess.check_output(["xcodebuild", "-version"], text=True).split()[1].split(".")[0])
    tool = ["xcrun", "xcresulttool"]
    legacy = ["--legacy"] if major >= 16 else []

    def read(ref=None):
        args = tool + ["get"] + (["object"] if legacy else []) + legacy
        args += ["--path", str(bundle), "--format", "json"]
        return json.loads(subprocess.check_output(args + (["--id", ref] if ref else [])))

    expected = {"palette-" + "-".join(case) for case in itertools.product(
        ["default", "brandWarm", "ocean", "iris"], ["light", "dark"],
        ["transactions", "insights", "plans", "settings", "categories", "editor"]
    )}
    output.mkdir(parents=True, exist_ok=True)
    captured = set()
    for action in objects(read(), "testsRef"):
        for test in objects(read(action["testsRef"]["id"]["_value"]), "summaryRef"):
            if "testPicnicPaletteGallery" not in test["name"]["_value"]:
                continue
            summary = read(test["summaryRef"]["id"]["_value"])
            for item in objects(summary, "payloadRef"):
                name = item.get("name", {}).get("_value", "")
                if name not in expected:
                    continue
                with tempfile.TemporaryDirectory(dir=output) as folder:
                    image = Path(folder) / (name + ".png")
                    args = tool + ["export"] + (["object"] if legacy else []) + legacy
                    subprocess.run(args + ["--path", str(bundle), "--type", "file",
                                   "--id", item["payloadRef"]["id"]["_value"],
                                   "--output-path", str(image)], check=True, stdout=subprocess.DEVNULL)
                    with image.open("rb") as stream:
                        if stream.read(8) != b"\x89PNG\r\n\x1a\n":
                            raise ValueError(f"Invalid PNG for {name}")
                    image.replace(output / image.name)
                    captured.add(name)
    if captured != expected:
        raise SystemExit(f"Missing screenshots: {sorted(expected - captured)}")
    print(f"Exported {len(captured)} screenshots to {output}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bundle", type=Path)
    parser.add_argument("output", type=Path)
    options = parser.parse_args()
    export(options.bundle, options.output)
