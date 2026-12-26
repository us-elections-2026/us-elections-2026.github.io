#!/bin/zsh
# Korea Watch 독립 사이트의 동향 DB를 옮긴다. 할 일은 모두 그 저장소의 scripts/daily.sh에 있다(2026-12-26부터 매일 따로 돈다).
# 주간 발행(publish_weekly.sh §2)이 부를 때는 push까지만 하고 게시와 라이브 확인을 기다리지 않는다. 바뀐 자료가 없으면 아무것도 하지 않는다.
#   KOREA_WATCH_REPO로 저장소 경로를 덮어쓸 수 있다(기본은 이 저장소의 형제 폴더).
# 실패하면 0이 아닌 값으로 끝나고, 호출부는 경고만 하고 주간 발행을 계속한다.
HERE="$(cd "$(dirname "$0")/.." && pwd)"
KW="${KOREA_WATCH_REPO:-$HERE/../korea-watch-2026}"
[ -f "$KW/scripts/daily.sh" ] || { echo "[kw-repo] 저장소 없음: $KW"; exit 1; }
exec zsh "$KW/scripts/daily.sh" --no-wait
