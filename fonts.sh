#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
# Keep the menu and the individual decision readout self-contained on Web.
# Web exports have no system CJK fallback.
python3 - <<'PY'
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess
from fontTools.ttLib import TTFont

assets = Path("game/assets")
texts = sorted(Path("game/src").rglob("*.gd")) + [Path("game/project.godot")]
extra = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789!@#$%^&*()+-=.,:;/>?[]()【】一二三四五六七八九十〇 —–·…“” → ×✓◇◆★▲▼—，。！？、（）：跟随　丛两任凝列务国孔展役水沟浅混登艇途锁陆"
chars = set(extra)
for path in texts:
    chars.update(path.read_text(encoding="utf-8"))
required = {ord(c) for c in chars if "\u3400" <= c <= "\u9fff"}
with TemporaryDirectory(dir=assets) as staging:
    folder = Path(staging)
    letters = folder / "letters"
    letters.write_text("".join(sorted(c for c in chars if c not in '\r\n\t')), encoding="utf-8")
    for weight in ("Regular", "Bold"):
        target = folder / f"Sans{weight}.otf"
        subprocess.run([
            "pyftsubset", f"/usr/share/fonts/opentype/noto/NotoSansCJK-{weight}.ttc",
            "--font-number=2", f"--text-file={letters}", f"--output-file={target}",
            "--layout-features=kern", "--no-hinting", "--no-recalc-timestamp"
        ], check=True)
        with TTFont(target) as font:
            missing = required.difference(font.getBestCmap())
        if missing:
            raise SystemExit(f"{weight} 缺字 " + "".join(map(chr, sorted(missing))))
    for font in folder.glob("*.otf"):
        font.replace(assets / font.name)
PY
