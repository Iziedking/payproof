#!/usr/bin/env bash
# P6: builds the whole site for DeWEB on host-service, from the workdir root, through the build
# hook: the landing at the root and the app under app/ (the layout the GitHub Pages mirror uses).
#   1. scripts/app/build.sh: npm ci --ignore-scripts, tsc, vite build of app/ into app/dist.
#   2. Assembles out/site: app/landing/{index.html,landing.css,landing.js}, app/landing/media/
#      {payproof-film.mp4,poster.jpg}, the three icons and the two lockups at the root; app/dist
#      under app/ (its fonts/ folder serves the landing too).
#   3. scripts/p2/deweb-plan.mts prepare out/site out/chain-site: the files in publish order with
#      chain/site/manifest.json (root index.html last), which DeWebPublish.s.sol reads.
# The owner copies nothing by hand: the agent brings out/chain-site back as chain/site.
set -euo pipefail
ROOT="$PWD"
bash scripts/app/build.sh
export PATH="$ROOT/tools/node-v24.22.1/bin:$PATH"

rm -rf out/site out/chain-site
mkdir -p out/site/media out/site/app
cp app/landing/index.html app/landing/landing.css app/landing/landing.js out/site/
cp app/landing/media/payproof-film.mp4 app/landing/media/poster.jpg out/site/media/
cp brand/favicon/favicon.svg brand/favicon/favicon-32.png brand/favicon/apple-touch-icon-180.png out/site/
cp brand/logo/payproof-lockup.svg brand/logo/payproof-lockup-on-dark.svg out/site/
cp -r app/dist/. out/site/app/

# Every landing link into the app and every app link back must resolve inside the site.
for f in app/index.html app/fonts/fonts.css media/payproof-film.mp4 media/poster.jpg payproof-lockup.svg; do
  [ -f "out/site/$f" ] || { echo "FAIL: out/site/$f missing"; exit 1; }
done
grep -q 'href="app/fonts/fonts.css"' out/site/index.html || { echo "FAIL: landing does not link app/fonts/fonts.css"; exit 1; }
if grep -rqE 'fonts\.(googleapis|gstatic)\.com' out/site --include=*.html --include=*.css --include=*.js; then
  echo "FAIL: a file still loads Google Fonts"; exit 1
fi

node scripts/p2/deweb-plan.mts prepare out/site out/chain-site > out/site-prepare.json
echo "--- site"
find out/chain-site -type f ! -name manifest.json | wc -l | xargs echo files:
find out/chain-site -type f ! -name manifest.json -printf '%s\n' | awk '{s+=$1} END {print "bytes:", s}'
sha256sum out/chain-site/index.html out/chain-site/app/index.html
