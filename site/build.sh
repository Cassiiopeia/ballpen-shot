#!/usr/bin/env bash
# Pages 산출물 조립: 루트 = 소개 페이지, app/ = Flutter 웹 빌드, privacy.html 주소 유지
# 사용: site/build.sh 출력폴더 [Flutter 웹 빌드 폴더]
set -euo pipefail
cd "$(dirname "$0")/.."
out="$1"
web="${2:-}"
mkdir -p "$out/images"
cp site/index.html site/style.css site/lang.js site/text.js site/app.js site/flutter_service_worker.js "$out/"
cp docs/images/* "$out/images/"
cp web/privacy.html "$out/"
if [ -n "$web" ]; then
  mkdir -p "$out/app"
  cp -r "$web/." "$out/app/"
fi
