#!/usr/bin/env bash
# _site의 모든 HTML을 StatiCrypt로 암호화(제자리). 배포 직전에 publish.yml이 실행한다.
# campaign-tracker-2026의 scripts/encrypt_site.sh와 같은 방식이다(2026-12-26).
# 비밀번호는 환경변수 SITE_PASSWORD(GitHub 시크릿, 값은 맥 키체인 us-research-pages와 같음)에서만 받는다. 저장소에 적지 않는다.
# salt는 .staticrypt.json에 고정(비밀 아님). 배포마다 바뀌면 '기억하기'가 풀린다.
# 비밀번호가 없거나, 평문 HTML이나 허용 목록 밖 파일이 남으면 실패하고 배포하지 않는다.
set -euo pipefail
: "${SITE_PASSWORD:?SITE_PASSWORD 없음}"
cd "$(dirname "$0")/.."
KEY="us_elections_2026"          # '기억하기' 저장 이름. 같은 도메인의 다른 사이트와 겹치지 않게 한다
python3 scripts/embed_data.py _site --seal-search --allow 'assets/[a-z_-]+\.(js|css)' --drop 'assets/candidates/*' \
  --page 'index.html=data/trends.json' --page 'dashboard.html=data/model_*.json' --page 'national.html=data/trends.json' \
  --page 'national.html=data/national_econ.json' --page 'national.html=data/pollster_series.json' \
  --page 'national.html=data/gas_prices.json' --page 'national.html=data/fec_timeline.json'
# 폴더를 입력으로 주면 -d 아래에 그 폴더 이름을 하나 더 붙인다(3.5.4 실측).
# 그래서 루트의 HTML 파일과, HTML이 든 하위 폴더 이름을 따로 넘겨 제자리에 쓰게 한다.
cd _site
targets=(*.html)
for d in */; do compgen -G "${d}*.html" >/dev/null && targets+=("${d%/}"); done
STATICRYPT_PASSWORD="$SITE_PASSWORD" npx -y staticrypt@3.5.4 "${targets[@]}" -r -d . -c ../.staticrypt.json --short --remember 30 \
  --template-title "미국 중간선거 한국어 브리핑" --template-instructions "비밀번호를 입력하십시오." \
  --template-button "열기" --template-placeholder "비밀번호" --template-remember "30일 동안 기억" \
  --template-error "비밀번호가 맞지 않습니다." --template-color-primary "#1f3a5f" --template-color-secondary "#f4f4f2" >/dev/null
find . -name '*.html' -print0 | xargs -0 perl -pi -e 's/"staticrypt_(passphrase|expiration)"/"staticrypt_$1_'"$KEY"'"/g'
n=$(find . -name '*.html' | wc -l | tr -d ' ')
plain=$(find . -name '*.html' -print0 | { xargs -0 grep -L 'staticryptEncryptedMsgUniqueVariableName' || true; } | wc -l | tr -d ' ')
echo "[encrypt] HTML ${n}개 중 평문 ${plain}개"
[ "$n" -gt 0 ] && [ "$plain" = 0 ] || { echo "✗ 평문 HTML이 남음. 배포 중단"; exit 1; }
