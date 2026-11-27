#!/usr/bin/env bash
# Builds the site's own font files on host-service, from the workdir root, through the build hook.
# Sources (read 2026-11-27):
#   - fonts: github.com/google/fonts at commit 5026800714d07231937d92eb4cceabf06e05d74e (main,
#     2026-11-26), files under ofl/, each checked against the Git blob id GitHub lists for it.
#     All four are under the SIL Open Font License 1.1; each OFL.txt is kept with the output.
#   - fontTools 4.68.0 (PyPI, 2026-10-27) and brotli 1.2.1 (PyPI, 2026-10-22), each wheel checked
#     against its PyPI SHA-256 and unpacked into tools/fontlib (the host has no venv or pip).
# Output: out/fonts/*.woff2, out/fonts/fonts.json (sizes, SHA-256, character counts) and the
# licences.
set -euo pipefail
ROOT="$PWD"
C=5026800714d07231937d92eb4cceabf06e05d74e
SRC="$ROOT/tools/fonts-src"
OUT="$ROOT/out/fonts"
mkdir -p "$SRC" "$OUT"

# host-service has no venv or pip for its Python 3.14, so the two wheels are fetched, checked
# against their PyPI SHA-256 and unpacked into tools/fontlib, which goes on PYTHONPATH.
LIB="$ROOT/tools/fontlib"
if [ ! -d "$LIB/fontTools" ] || [ ! -d "$LIB/brotli" ] && [ ! -f "$LIB/brotli.py" ]; then
  rm -rf "$LIB" && mkdir -p "$LIB" "$ROOT/tools/dl"
  while read -r url sha; do
    w="$ROOT/tools/dl/$(basename "$url")"
    [ -s "$w" ] || curl -fsSL -o "$w" "$url"
    echo "$sha  $w" | sha256sum -c - >/dev/null || { echo "FAIL: $w"; exit 1; }
    python3 -c "import zipfile,sys;zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])" "$w" "$LIB"
  done <<'WHL'
https://files.pythonhosted.org/packages/35/74/4ea331ecc65ba05a58b1e4e8ccd604c8a15565f876dfbf93fc2a2ea2e22b/fonttools-4.68.0-py3-none-any.whl d76f8fdcb6936f5e1045a0c9dd721a4bf11112e60d1e243bfa1d39f06a8b3104
https://files.pythonhosted.org/packages/c4/07/8948582ce173e8e43cea9fadb8c3c3ea94800fb9814119c9239c1ae6c797/brotli-1.2.1-cp314-cp314-manylinux2014_x86_64.manylinux_2_17_x86_64.whl a998857af4fcd19920bdf5f30f0f1a23f38472a703d33e49168cd4fd32438377
WHL
fi

# path under ofl/ and the Git blob id GitHub's contents API lists for it at commit $C
while read -r path blob; do
  f="$SRC/$(basename "$path")"
  [ -s "$f" ] || curl -g -fsSL -o "$f" "https://raw.githubusercontent.com/google/fonts/$C/ofl/$path"
  got=$(python3 -c "import hashlib,sys;d=open(sys.argv[1],'rb').read();print(hashlib.sha1(b'blob %d\0'%len(d)+d).hexdigest())" "$f")
  [ "$got" = "$blob" ] || { echo "FAIL: $path blob $got, want $blob"; exit 1; }
  echo "ok $path $(wc -c < "$f") bytes"
done <<'LIST'
bricolagegrotesque/BricolageGrotesque[opsz,wdth,wght].ttf 9a4ca271ff84357bb8f8830ce71b85ea3571f731
figtree/Figtree[wght].ttf 579e2ab5f30beb21cd0b618dd0796b0fce0eff8e
jetbrainsmono/JetBrainsMono[wght].ttf aa310be8b717fe3774f9444dd89d5f4101cc6d10
notosanssc/NotoSansSC[wght].ttf fb0637bafbcd804fe32152370a1225990745b4bc
LIST
for d in bricolagegrotesque:a397658a5c4ab27c349964553b7caca61a4346f6 figtree:80b12bb3d0c0942676657ef6d125daf4a1e1346d jetbrainsmono:821a3dac22aff15a1f1c9689a1d79c45bb58ca39 notosanssc:1c9f43281b8f216c5461fe9ac729afbade7724e4; do
  name=${d%%:*}; blob=${d##*:}
  curl -fsSL -o "$OUT/OFL-$name.txt" "https://raw.githubusercontent.com/google/fonts/$C/ofl/$name/OFL.txt"
  got=$(python3 -c "import hashlib,sys;d=open(sys.argv[1],'rb').read();print(hashlib.sha1(b'blob %d\0'%len(d)+d).hexdigest())" "$OUT/OFL-$name.txt")
  [ "$got" = "$blob" ] || { echo "FAIL: OFL $name"; exit 1; }
done

PYTHONPATH="$LIB" python3 scripts/p6/fonts-subset.py "$SRC" "$ROOT" "$OUT"
ls -l "$OUT"
