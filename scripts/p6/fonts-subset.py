"""Cuts the four site fonts down to the weights and characters the landing and the app use, as
WOFF2, so the site needs no font server (owner, 2026-11-27: host the fonts inside the site).

Run by scripts/p6/fonts-build.sh on host-service with fontTools 4.68.0 and brotli 1.2.1.
Usage: fonts-subset.py <font source dir> <repo root> <out dir>

Characters: every character in app/src (.ts, .tsx, .json), app/index.html, app/landing/index.html
and app/landing/landing.js, plus printable ASCII. Han characters and CJK punctuation go to
Noto Sans SC; everything else to the three Latin fonts. Weights: the ones the CSS uses
(Bricolage Grotesque 700 with its optical size axis; Figtree 400 to 600; JetBrains Mono 400 to
500; Noto Sans SC 400 to 500), kept as variable ranges where there is more than one.
"""
import hashlib
import json
import pathlib
import sys
import unicodedata

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

src_dir, root, out_dir = (pathlib.Path(a) for a in sys.argv[1:4])
out_dir.mkdir(parents=True, exist_ok=True)

files = [p for p in (root / "app" / "src").rglob("*") if p.suffix in (".ts", ".tsx", ".json")]
files += [root / "app" / "index.html", root / "app" / "landing" / "index.html", root / "app" / "landing" / "landing.js"]
text = "".join(p.read_text(encoding="utf-8") for p in sorted(files))
chars = set(text) | {chr(c) for c in range(0x20, 0x7F)}
chars = {c for c in chars if unicodedata.category(c)[0] != "C"}  # no control characters


def is_cjk(c):
    o = ord(c)
    return (0x3000 <= o <= 0x303F or 0x3400 <= o <= 0x4DBF or 0x4E00 <= o <= 0x9FFF
            or 0xF900 <= o <= 0xFAFF or 0xFF00 <= o <= 0xFFEF)


cjk = sorted(c for c in chars if is_cjk(c))
latin = sorted(c for c in chars if not is_cjk(c))

FONTS = [
    # out name, source file, axis limits, characters, CSS family, CSS weight
    ("bricolage-grotesque-700.woff2", "BricolageGrotesque[opsz,wdth,wght].ttf", {"wght": 700, "wdth": 100}, latin, "Bricolage Grotesque", "700"),
    ("figtree-400-600.woff2", "Figtree[wght].ttf", {"wght": (400, 600)}, latin, "Figtree", "400 600"),
    ("jetbrains-mono-400-500.woff2", "JetBrainsMono[wght].ttf", {"wght": (400, 500)}, latin, "JetBrains Mono", "400 500"),
    ("noto-sans-sc-400-500.woff2", "NotoSansSC[wght].ttf", {"wght": (400, 500)}, cjk, "Noto Sans SC", "400 500"),
]

report = {"fontTools": __import__("fontTools").version, "sourceFiles": [str(p.relative_to(root)) for p in sorted(files)],
          "latinChars": len(latin), "cjkChars": len(cjk), "fonts": []}
for name, src, limits, cs, family, weight in FONTS:
    font = TTFont(src_dir / src)
    # Subset first (the Chinese source is 17.8 MB), then fix or narrow the weight axis.
    opts = subset.Options()
    opts.layout_features = ["*"]  # keep every feature: the CSS uses tabular figures
    opts.name_IDs = ["*"]
    opts.notdef_outline = True
    sub = subset.Subsetter(opts)
    sub.populate(unicodes=[ord(c) for c in cs])
    sub.subset(font)
    font = instancer.instantiateVariableFont(font, limits)
    path = out_dir / name
    font.flavor = "woff2"
    font.save(path)
    data = path.read_bytes()
    missing = [c for c in cs if ord(c) not in font.getBestCmap()]
    report["fonts"].append({"file": name, "source": src, "family": family, "weight": weight, "limits": {k: list(v) if isinstance(v, tuple) else v for k, v in limits.items()},
                            "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(), "glyphs": len(font.getGlyphOrder()),
                            "missing": "".join(missing)})
    print(f"{name}: {len(data)} bytes, {len(font.getGlyphOrder())} glyphs, {len(missing)} characters not in the font")

(out_dir / "fonts.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
print(f"latin characters {len(latin)}, cjk characters {len(cjk)}, total bytes {sum(f['bytes'] for f in report['fonts'])}")
