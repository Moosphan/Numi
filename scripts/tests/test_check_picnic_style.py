from pathlib import Path

import pytest

from scripts.check_picnic_style import check


def findings(source: str, filename: str = "Example.swift"):
    return check(Path(filename), source, {"book", "wallet.pass"}, {"sticker28", "pen"})


@pytest.mark.parametrize("source", [
    '.confirmationDialog("Discard", isPresented: $confirm) {}',
    '.alert("Failed", isPresented: $failed) {}',
    '.sheet(item: $selection) { item in Detail(item) }',
    '.font(.system(size: 12))', '.font(.headline)', '.foregroundStyle(.white)',
    '.background(Color.orange)', '.background(NumiColor.iconBackground)',
    'LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)',
    '.clipShape(RoundedRectangle(cornerRadius: 10))', '.clipShape(Capsule())', 'withAnimation { submit() }', 'withAnimation(.easeOut) {}',
    'Image(systemName: "book")', 'Label("Label", systemImage: "book")',
    'NumiSymbol(systemName: "no.mapping")', 'Label("Label", picnicSymbol: "no.mapping")',
    'PicnicIcon(name: "missing")',
])
def test_reports_location_for_direct_style_bypasses(source: str):
    errors = findings("// This is a comment\n" + source)
    assert errors and errors[0].startswith("Example.swift:2:")


def test_custom_controls_and_system_share_remain_available():
    assert not findings("""
        // .alert("example")
        NumiSymbol(systemName: "book").numiIconTile()
        Label("Card", picnicSymbol: "wallet.pass").font(NumiFont.body)
        PicnicIcon(name: "pen")
        .numiPrompt(title, isPresented: $shown)
        .numiSheet(item: $item) { item in Details(item) }
        .sheet(item: $share) { item in
            #if canImport(UIKit)
            NumiShareSheet(items: [item.url])
            #endif
        }
        .animation(NumiMotion.press(reduce: reduce), value: selected)
    """)


def test_legacy_symbol_fallback_is_limited_to_resolver():
    code = "Image(systemName: iconName)"
    assert not findings(code, "CategoryIconView.swift")
    assert findings(code)
    assert findings('Image(systemName: "new.icon")', "CategoryIconView.swift")
