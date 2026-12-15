"""Build OFL UI subsets. Requires fonttools[woff], freetype-py and Resource Han Rounded CN v0.990.

Download RHR-CN-0.990.7z from github.com/CyanoHao/Resource-Han-Rounded/releases/tag/v0.990
and pass its extracted directory as the sole argument. No font downloads occur at runtime.
"""
import json
from pathlib import Path
import sys
import freetype as ft
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

root = Path(__file__).resolve().parents[1]
design = root / "docs/design/numi-picnic"
dest = root / "Sources/NumiAppUI/Assets/Fonts"


def strings(value):
    if isinstance(value, dict):
        for key, item in value.items():
            if key == "value" and isinstance(item, str):
                yield item
            else:
                yield from strings(item)


def characters():
    codes = set(range(32, 256))
    # Cover common names and notes independently of the bundled translations.
    # GB 2312 levels one and two, plus kana and the transfer arrow.
    for lead in range(0xB0, 0xF8):
        for trail in range(0xA1, 0xFF):
            codes.update(map(ord, bytes([lead, trail]).decode("gb2312", errors="ignore")))
    codes.update(range(0x3041, 0x3100))
    codes.add(0x2192)
    for start, end in [(0x2000, 0x2070), (0x20a0, 0x20d0), (0x3000, 0x3100), (0xff01, 0xffef)]:
        codes.update(range(start, end))
    codes.update(map(ord, "−〇一二三四五六七八九十百千万亿年月日周星期上午下午"))
    for tree in ["App/NumiApp", "Sources"]:
        for catalog in (root / tree).rglob("*.xcstrings"):
            for text in strings(json.loads(catalog.read_text())):
                codes.update(map(ord, text))
    return codes


def build(bold):
    style = "Bold" if bold else "Regular"
    latin = instantiateVariableFont(TTFont(design / "nunito.woff2"), {"wght": 850 if bold else 560})
    chinese = design / "huninn.ttf"
    supplement = Path(sys.argv[1]) / "ResourceHanRoundedCN-Medium.ttf"
    sources = [latin, TTFont(chinese), TTFont(supplement)]
    assert all(f["head"].unitsPerEm == 1000 for f in sources)
    maps = [font.getBestCmap() for font in sources]
    sets = [font.getGlyphSet() for font in sources]
    # Preserve Huninn's contours in headings with a modest 0.028 em weight increase.
    faces = [None, ft.Face(str(chinese)), ft.Face(str(supplement))]
    cmap, glyphs, metrics = {}, {}, {}
    counts = [0, 0, 0]
    for code in [-1] + sorted(characters()):
        index = next((i for i, m in enumerate(maps) if code in m), None)
        if code < 0:
            index = 0
        elif index is None:
            if 0x4e00 <= code <= 0x9fff:
                raise ValueError(f"Missing glyph {chr(code)}")
            continue
        counts[index] += 1
        name = maps[index].get(code, ".notdef")
        key = f"uni{code:04X}" if code >= 0 else ".notdef"
        if code >= 0:
            cmap[code] = key
        width, lsb = sources[index]["hmtx"][name]
        pen = TTGlyphPen(None)
        if bold and index and code >= 0x3000:
            face = faces[index]
            face.load_char(code, ft.FT_LOAD_NO_SCALE | ft.FT_LOAD_NO_HINTING)
            outline = face.glyph.outline
            if outline.points:
                if ft.FT_Outline_EmboldenXY(ft.byref(outline._FT_Outline), 28, 28):
                    raise ValueError(f"Cannot embolden {chr(code)}")
                points = [(x - 14, y - 14) for x, y in outline.points]
                pen.points.extend(points)
                pen.types.extend(t & 1 for t in outline.tags)
                pen.endPts.extend(outline.contours)
                lsb = min(x for x, _ in points)
        else:
            recording = DecomposingRecordingPen(sets[index])
            sets[index][name].draw(recording)
            recording.replay(pen)
        glyphs[key] = pen.glyph()
        metrics[key] = width, lsb

    fb = FontBuilder(1000, isTTF=True)
    fb.setupGlyphOrder(list(glyphs))
    fb.setupCharacterMap(cmap)
    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics(metrics)
    fb.setupHorizontalHeader(ascent=980, descent=-260)
    fb.setupNameTable(dict(
        familyName="Numi Picnic", styleName=style, fullName="Numi Picnic " + style,
        psName="NumiPicnic-" + style, uniqueFontIdentifier="NumiPicnic-1.0-" + style,
        copyright="\n".join(f["name"].getDebugName(0) for f in sources),
        licenseDescription="Derived from Nunito, Huninn and Resource Han Rounded CN under SIL OFL 1.1.",
        licenseInfoURL="https://openfontlicense.org/"))
    fb.setupOS2(sTypoAscender=980, sTypoDescender=-260, usWinAscent=1050, usWinDescent=320,
                usWeightClass=700 if bold else 400, fsSelection=32 if bold else 64)
    fb.setupPost()
    fb.font["head"].macStyle = int(bold)
    fb.font.recalcTimestamp = False
    fb.font["head"].created = fb.font["head"].modified = 3800000000
    fb.save(dest / ("NumiPicnic-" + style + ".ttf"))
    print(style, len(cmap), "glyphs from Nunito, Huninn, RHR", counts)


if __name__ == "__main__":
    for is_bold in [False, True]:
        build(is_bold)
