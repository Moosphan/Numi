"""Flag common SwiftUI design regressions in app-owned views (literal call sites only)."""
from __future__ import annotations

from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
UI = ROOT / "Sources/NumiAppUI"
RULES = {
    "Use numiPrompt": r"\.(?:alert|confirmationDialog)\s*\(",
    "Use NumiFont": r"\.font\s*\(\s*(?:Font)?\.|(?<!\w)(?:UI)?Font\.system",
    "Use solid theme colours": r"\b(?:Linear|Radial|Angular|Mesh)Gradient\s*\(|\.gradient\b",
    "Use NumiColor": r"\bColor\s*\(\s*red:\s*\d|\bColor\.(?:black|white|gray|orange|blue|green|red)\b|\.(?:foregroundStyle|foregroundColor|tint|background|fill|strokeBorder)\s*\(\s*(?:Color)?\.(?:black|white|secondary|primary|red|blue|orange|green|gray)\b",
    "Use numiCard, numiChoice or NumiPaper": r"\.clipShape\(\s*RoundedRectangle\(|\.background\(\s*RoundedRectangle\(",
    "Use numiBadge or NumiPaper": r"\.clipShape\(\s*Capsule\(|\bin:\s*Capsule\(",
    "Use numiIconTile or NumiPaper": r"\.background\(\s*NumiColor\.iconBackground\s*\)",
    "Respect Reduce Motion": r"\bwithAnimation\s*\{|(?:\bwithAnimation|\.animation)\(\s*\.(?:spring|ease\w+|linear|default)\b",
    "Use hand-drawn menu icons": r"\bLabel\s*\([^\n]*\bsystemImage:",
}
# Only the asset resolver and user-selected legacy category symbols may fall back to SF Symbols.
FALLBACKS = {
    "NumiPicnic.swift": {'"questionmark.circle"', 'key'},
    "CategoryIconView.swift": {'iconName'},
}
SYMBOL = re.compile(r'\b(?:NumiSymbol\s*\(\s*systemName|picnicSymbol|iconName|symbol|icon|systemImage)\s*:\s*"([\w.-]+)"')
IMAGE = re.compile(r'\b(?:PicnicIcon\s*\(\s*name:|PicnicArt\.image\()\s*"([\w.-]+)"')


def check(path: Path, source: str, symbols: set[str], assets: set[str]) -> list[str]:
    errors = []
    source = re.sub(r"(?m)^[ \t]*//[^\n]*", "", source)

    def report(match, reason):
        line = source.count("\n", 0, match.start()) + 1
        errors.append(f"{path}:{line}: {reason}")

    for reason, pattern in RULES.items():
        if path.name == "NumiColor.swift" and reason == "Use NumiColor":
            continue
        for match in re.finditer(pattern, source):
            report(match, reason)
    for match in re.finditer(r"\bImage\s*\(\s*systemName:\s*([^)]+)\)", source):
        if match[1].strip() not in FALLBACKS.get(path.name, set()):
            report(match, "Use NumiSymbol or PicnicIcon")
    for match in re.finditer(r"\.sheet\s*\(", source):
        # UIKit activity controllers supply their own chrome.
        if not re.match(r"\.sheet\([^)]*\)\s*\{\s*\w+\s+in\s*(?:#if canImport\(UIKit\)\s*)?NumiShareSheet\(",
                        source[match.start():]):
            report(match, "Use numiSheet for app content")
    for match in SYMBOL.finditer(source):
        key = match[1]
        if key not in symbols and not (match[0].startswith('icon:') and key in assets):
            report(match, f"Missing Picnic symbol mapping for {key}")
    for match in IMAGE.finditer(source):
        if match[1] not in assets:
            report(match, f"Missing Picnic image {match[1]}")
    return errors


def main() -> int:
    catalog = (UI / "DesignSystem/NumiPicnic.swift").read_text()
    symbols = set(re.findall(r'"([\w.-]+)"\s*:\s*"[\w.-]+"', catalog))
    assets = {p.stem[len("picnic-"):] for p in (UI / "Assets/Picnic").glob("picnic-*.png")}
    files = [p for root in [ROOT / "App/NumiApp", UI] for p in root.rglob("*.swift")
             if not {"Assets", "PreviewSupport"}.intersection(p.relative_to(root).parts)]
    if not files or not assets or not symbols:
        raise SystemExit("Missing UI sources or Picnic resources")
    errors = [error for p in sorted(files) for error in check(p.relative_to(ROOT), p.read_text(), symbols, assets)]
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print(f"Picnic style checks passed for {len(files)} Swift files.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
