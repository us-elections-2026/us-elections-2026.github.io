#!/bin/zsh
# Korea Watch 독립 사이트(woochangkang/korea-watch-2026)에 동향 DB를 동기화하고 push한다.
#   _NIS korea_watch_db.csv → korea-watch-2026/data/korea_watch.csv → 한국어 제목 → 별 → 검사 → 커밋 → push
#   push하면 그 저장소의 publish.yml이 렌더·배포한다.
#
# 배경(2026-12-01): 11-09 사이트 분리 뒤 publish_weekly.sh §2는 이 저장소(us_elections)의
#   data/korea_watch.csv만 갱신했고, 독립 사이트의 DB는 11-06에서 멈춰 있었다.
#
# 사용: scripts/sync_korea_watch_repo.sh   (publish_weekly.sh §2가 호출, 단독 실행도 가능)
#   KOREA_WATCH_REPO로 저장소 경로를 덮어쓸 수 있다(기본은 이 저장소의 형제 폴더).
# 실패해도 주간 발행을 멈추지 않도록 호출부에서 경고 후 계속한다. 이 스크립트는 실패 시 0이 아닌 값으로 끝난다.
set -u
export LANG=en_US.UTF-8
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:$PATH"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
KW="${KOREA_WATCH_REPO:-$HERE/../korea-watch-2026}"

[ -d "$KW/.git" ] || { echo "[kw-repo] 저장소 없음: $KW"; exit 1; }
cd "$KW" || exit 1
[ "$(git branch --show-current)" = "main" ] || { echo "[kw-repo] main 브랜치가 아님 — 중단"; exit 1; }
git pull -q --ff-only || { echo "[kw-repo] pull --ff-only 실패(로컬 변경 확인) — 중단"; exit 1; }

python3 scripts/sync_korea_watch.py || { echo "[kw-repo] 동기화 실패 — 중단"; exit 1; }

# 새 영어 기록에 한국어 제목을 붙인다(2026-12-26). 실패하거나 5분을 넘기면 영어로 두고 계속한다.
python3 scripts/title_ko.py || echo "[kw-repo] ! 한국어 제목 단계 실패(영어로 두고 계속)"

# 새 기록에 별 셋 여부를 매긴다(2026-12-26). 실패하거나 4분 30초를 넘기면 수집 값을 쓰고 계속한다.
python3 scripts/stars.py || echo "[kw-repo] ! 별 매기기 단계 실패(수집 값을 쓰고 계속)"

FILES=(data/korea_watch.csv data/korea_watch_ko.csv data/korea_watch_star.csv data/korea_watch_skip.csv)
if git diff --quiet -- $FILES; then
  echo "[kw-repo] 변경 없음"
  exit 0
fi

python3 scripts/check_korea_weekly.py || {
  echo "[kw-repo] 데이터 검사 실패 — 변경을 되돌리고 중단"
  git checkout -- $FILES
  exit 1
}

git commit -q -m "동향 DB 주간 동기화 ($(date +%F))" -- $FILES &&
  git push -q origin main &&
  echo "[kw-repo] ✅ push 완료 → korea-watch-2026 배포 트리거" ||
  { echo "[kw-repo] 커밋 또는 push 실패"; exit 1; }
