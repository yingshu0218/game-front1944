set -e
cat game/src/*.gd game/project.godot | tr -d '\t\r' > letters
echo 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789!@#$%^&*()+-=.,:;/>?[]()【】一二三四五六七八九十〇 —–·…“” → ×✓◇◆★▲▼—，。！？、（）：跟随' >> letters
for cut in Regular Bold; do
pyftsubset /usr/share/fonts/opentype/noto/NotoSansCJK-$cut.ttc --font-number=2 --text-file=letters --output-file=game/assets/Sans$cut.otf --layout-features='kern' --no-hinting --no-recalc-timestamp
done
