#!/bin/zsh
# 일일 발행 — 상원 일일 브리핑(KR)을 data/senate_daily_log.json 에 적재하고 사이트를 재발행한다.
#   Cowork 상원 일일 작업(~07:00 KST)이 _NIS senate_daily/ 에 파일을 남긴 뒤,
#   별도 Cowork 예약 작업(10:15 KST)이 이 스크립트를 호출한다(publish_weekly.sh와 같은 방식).
#
# 사용: scripts/publish_daily.sh [YYYY-MM-DD ...]   # 날짜 생략 시 오늘(KST). 여러 날짜 가능
#       scripts/publish_daily.sh --catchup         # 로그 as_of 이후~오늘 중 정리본/원문이 있는 날짜 전부
#       NO_COMMIT=1 scripts/publish_daily.sh ...   # 적재·검증·렌더까지만(주간 발행이 함께 커밋할 때)
#       DRY_RUN=1 scripts/publish_daily.sh          # push 직전까지만(커밋 안 함)
#       PD_CI=1 scripts/publish_daily.sh --catchup   # GitHub Actions(daily.yml): R·quarto 없이 적재·커밋·push, 검증·렌더는 publish.yml
#
# 설계 원칙(publish_weekly.sh 계승):
#   - main 브랜치에서만 동작. Dropbox 충돌 사본이 있으면 중단.
#   - 그날 일일 브리핑이 없으면 '발행 없음'으로 정상 종료(0) — 결손을 만들어 채우지 않는다.
#   - 검증(validate_data.R)·렌더(quarto render)는 하드 게이트. 깨지면 발행하지 않는다.
#   - 스테이징은 data/senate_daily_log.json 한 파일만. 사람이 편집 중인 다른 파일을 딸려 보내지 않는다
#     (주간 발행은 디렉터리째 스테이징하지만, 일일은 매일 돌므로 범위를 좁힌다).
#   - 주간 발행(일요일 밤)과 시간대가 겹치지 않는다. 겹치더라도 rebase로 흡수한다.
set -u
set -o pipefail  # 검사 → tee → tail에서 앞단 Python 실패를 숨기지 않는다
# zsh는 기본적으로 $VAR를 단어로 나누지 않는다 — `for DATE in $DATES`가 18개 날짜를 한 문자열로 돌린
# 사고(2026-09-25). sh 방식 단어 분리를 켠다(bash에서는 무해).
setopt sh_word_split 2>/dev/null || true
export LANG=en_US.UTF-8
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:$PATH"
REPO="${US_ELECTIONS_REPO:-$(cd "$(dirname "$0")/.." && pwd)}"
LOG="data/senate_daily_log.json"
POLLS="data/senate_polls.csv"
LEDGER="data/state_ledger.json"
TRACKER="data/tracker_senate_ads.json"   # 선거운동 트래커 FEC 독립지출(후보 카드 펀드레이징 행) — 2026-10-24
SNAPJ="data/race_snapshots.json"; SNAPD="assets/snapshots"   # 주별 스냅샷(조사 추이+등급 변화) — 2026-10-31

# 실행 기록 — 예약 작업(Cowork VM 샌드박스)의 출력은 대화에만 남아 나중에 볼 수 없다.
# 어느 단계에서 멈췄는지 파일로 남긴다(2026-09-24 신설). 10줄 남짓, 매 실행 append.
# 로그는 저장소 안(.publish_daily.log, gitignore)에 둔다 — 예약 실행은 $HOME이 실제 홈이 아닐 수 있어
# ~/.cache 로 쓰면 호스트에서 찾을 수 없다(2026-09-25: 9/23~25 실행 흔적이 호스트에 전혀 없었던 이유로 추정).
LOGF="${PD_LOG:-$REPO/.publish_daily.log}"
mkdir -p "$(dirname "$LOGF")" 2>/dev/null
step() { echo "[$(date '+%m-%d %H:%M:%S')] $*" >> "$LOGF"; echo "[daily] $*"; }
echo "===== $(date '+%Y-%m-%d %H:%M:%S') publish_daily.sh 시작 · host=$(hostname -s) · user=$(id -un) · HOME=$HOME · pwd=$(pwd) · PATH=$PATH =====" >> "$LOGF"

cd "$REPO" || { echo "[daily] repo 접근 불가: $REPO"; exit 1; }

# 필요한 도구가 다 있는지 먼저 본다 — 데이터를 건드리기 전에 확인해야, 환경이 다른 곳에서
# 돌았을 때 작업트리에 잔재를 남기지 않는다(9/23 사고의 재발 방지).
missing=""
TOOLS="git python3 Rscript quarto"; [ "${PD_CI:-0}" = "1" ] && TOOLS="git python3"
for t in $TOOLS; do
  command -v "$t" >/dev/null 2>&1 || missing="$missing $t"
done
if [ -n "$missing" ]; then
  step "✗ 실행 환경에 없는 도구:$missing — 중단(데이터 미변경). PATH=$PATH"
  exit 1
fi
step "환경 확인 — $(git --version | head -1) · $(quarto --version 2>/dev/null | head -1) · R $(Rscript -e 'cat(as.character(getRversion()))' 2>/dev/null)${PD_CI:+ · CI 모드(검증·렌더는 publish.yml)}"
git rev-parse --git-dir >/dev/null 2>&1 || { echo "[daily] git 레포가 아님: $REPO"; exit 1; }
br=$(git branch --show-current)
[ "$br" = "main" ] || { step "✗ main 브랜치가 아님(현재 '$br') — 중단"; exit 1; }

# Dropbox 충돌 사본 차단 — publish_weekly.sh와 같은 패턴(한글 리터럴 금지, NFD 문제)
conflicts=$(find . -path ./.git -prune -o -path ./.claude -prune -o -path ./_site -prune -o \
  \( -iname '* (*[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9])*' \
     -o -iname '*conflicted copy*' -o -iname '*conflicted-copy*' \) -print 2>/dev/null)
if [ -n "$conflicts" ]; then
  step "✗ Dropbox 충돌 사본이 있어 중단"; echo "$conflicts" | sed 's/^/    /' | tee -a "$LOGF"; exit 1
fi

# Dropbox 동기화 레포의 낡은 git 잠금 파일 처리 (2026-09-21·09-24 두 차례 실측).
#   이 레포는 CloudStorage 아래에 있어, 예약 실행이 중간에 끊기거나 Dropbox가 파일을
#   되살리면 .git/index.lock 이 남아 이후 모든 git 명령이 막힌다(9/24에는 이 때문에
#   이틀치 발행이 통째로 멈췄다). 돌고 있는 git 프로세스가 없고 2분 이상 묵은 잠금만 지운다.
#   index.lock 만이 아니다 — ORIG_HEAD.lock·refs/**.lock·objects/maintenance.lock 도 남는다(9/24 실측).
#   동시 실행 판정은 프로세스 탐지가 아니라 잠금 나이로 한다 — `pgrep -f git`은 이 스크립트를
#   부른 셸 명령줄까지 잡아 오탐이 난다(9/24 실측). git 작업은 초 단위라 2분 넘은 잠금은 잔재다.
now=$(date +%s); fresh=0; cleaned=0
for lk in $(find .git -maxdepth 3 -name "*.lock" 2>/dev/null); do
  age=$(( now - $(stat -f %m "$lk" 2>/dev/null || stat -c %Y "$lk" 2>/dev/null || echo "$now") ))
  if [ "$age" -ge 120 ]; then rm -f "$lk"; cleaned=$((cleaned+1)); else fresh=$((fresh+1)); fi
done
[ "$cleaned" -gt 0 ] && echo "[daily] ! 낡은 git 잠금 ${cleaned}개 제거"
if [ "$fresh" -gt 0 ]; then
  echo "[daily] ✗ 방금 생긴 git 잠금 ${fresh}개 — 잠시 후 재시도"; exit 1
fi

# 중단되더라도 작업트리를 깨끗이 되돌린다 — 커밋 전에 죽으면 다음 날 실행이 시작 가드에
# 걸려 연쇄로 멈춘다(9/23 실측). 커밋에 성공하면 되돌리지 않는다.
WROTE=0; COMMITTED=0
cleanup() {
  rc=$?
  if [ "$rc" != "0" ] && [ "$WROTE" = "1" ] && [ "$COMMITTED" = "0" ]; then
    echo "[$(date '+%m-%d %H:%M:%S')] ! 중단(rc=$rc) — 작업트리 되돌림" >> "$LOGF"
    echo "[daily] ! 중단 — 작업트리 되돌림($LOG, $POLLS)"
    find .git -maxdepth 3 -name "*.lock" -delete 2>/dev/null   # 되돌리기가 잠금에 막히지 않게
    git checkout -- "$LOG" "$POLLS" "$LEDGER" "$TRACKER" "$SNAPJ" "$SNAPD" 2>/dev/null || echo "[daily] ! 되돌림 실패 — 다음 실행은 PD_RESET=1 필요"
  fi
}
trap cleanup EXIT INT TERM

# 로그·조사 CSV에 미커밋 변경이 있으면(사람이 손댄 것) 덮어쓰지 않는다
#   PD_RESET=1 로 실행하면 그 변경을 버리고 진행한다(끊긴 실행의 잔재를 치울 때).
# NO_COMMIT(주간 발행이 부른 경우)은 예외 — 주간의 (8)단계가 방금 senate_polls.csv 등을 고쳐 둔 상태라
# 이 가드에 늘 걸린다(2026-10-05 실측: 주간이 조사 4행을 더해 둔 뒤 catch-up이 조용히 중단돼 10/4가 빠짐).
# 그 변경은 주간이 함께 커밋하므로 덮어쓰기 위험이 없다. 같은 이유로 실패 시 되돌림(trap)도 하지 않는다.
if [ "${NO_COMMIT:-0}" = "1" ]; then
  step "NO_COMMIT — 미커밋 변경 가드·실패 시 되돌림 생략(주간 발행이 커밋)"
  COMMITTED=1
else
for f in "$LOG" "$POLLS" "$LEDGER" "$TRACKER"; do
  if ! git diff --quiet -- "$f" 2>/dev/null; then
    if [ "${PD_RESET:-0}" = "1" ]; then
      echo "[daily] ! PD_RESET=1 — $f 의 미커밋 변경을 버리고 진행"; git checkout -- "$f"
    else
      step "✗ $f 에 미커밋 변경이 있어 중단 — 내용을 확인해 커밋하거나, 끊긴 실행의 잔재라면 PD_RESET=1 로 재실행"
      git --no-pager diff --stat -- "$f" | sed 's/^/    /'
      exit 1
    fi
  fi
done
fi

echo "[daily] 최신 main 동기화(pull --ff-only)"
git fetch origin main -q || { step "✗ main 동기화 fetch 실패 — 중단"; exit 1; }
git merge --ff-only origin/main -q 2>/dev/null || echo "[daily] (ff-only 불가 — 로컬 커밋 존재, 계속)"

# 0.5) 날짜 목록 — 인자로 받은 날짜들, 또는 --catchup(로그 as_of 다음 날~오늘 중 파일이 있는 날), 기본은 오늘
if ! SRC_DIR="$(python3 - <<'PY'
import importlib.util
spec = importlib.util.spec_from_file_location("ing", "scripts/ingest_senate_daily.py"); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
print(m.DEFAULT_SRC)
PY
)"; then
  step "✗ 원천 경로 결정 실패 — 중단(새 날짜 없음으로 처리하지 않음)"; exit 1
fi
[ -n "$SRC_DIR" ] && [ -d "$SRC_DIR" ] && [ -r "$SRC_DIR" ] || {
  step "✗ 원천 폴더가 없거나 읽을 수 없음 — 중단"; exit 1; }
TODAY="$(TZ=Asia/Seoul date +%F)"
if [ "${1:-}" = "--catchup" ]; then
  ASOF="$(python3 -c "import json;print(json.load(open('$LOG')).get('as_of') or '2000-01-01')")" || {
    step "✗ 현재 데이터 기준일 읽기 실패 — 중단"; exit 1; }
  if ! DATES="$(python3 - "$SRC_DIR" "$ASOF" "$TODAY" <<'PY'
import sys, pathlib, datetime as dt
src, asof, today = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3]
d = dt.date.fromisoformat(asof) + dt.timedelta(days=1); end = dt.date.fromisoformat(today); out = []
while d <= end:
    s = d.isoformat()
    if (src / "site" / f"{s}_site_KR.md").exists() or (src / f"{s}_일일브리핑_KR.md").exists(): out.append(s)
    d += dt.timedelta(days=1)
print(" ".join(out))
PY
)"; then
    step "✗ catch-up 날짜 탐색 실패 — 중단"; exit 1
  fi
  [ -n "$DATES" ] || { step "catch-up — $ASOF 이후 새 날짜 없음(정상 종료)"; exit 0; }
  step "catch-up 대상: $DATES"
elif [ $# -ge 1 ]; then DATES="$*"; else DATES="$TODAY"; fi

# 0.5) VoteHub 공개 API로 상원 조사 보충(실사 기간·원출처 URL 있는 행만 append; 실패해도 계속) — 2026-10-13
#      생성 파일(data/votehub_senate_polls.json·senate_polls_candidates_votehub.csv)은 git 추적 안 함(.gitignore) —
#      추적하면 stage·DRY_RUN 복원·실패 정리 목록 밖의 변경이 남아 rebase가 dirty worktree로 막힌다(Codex 검토 10/13).
#      여기서 POLLS가 바뀌므로 WROTE=1을 먼저 세워, 이후 정리본 대조 실패 등으로 중단돼도 cleanup이 되돌린다.
if [ "${PD_CI:-0}" != "1" ]; then
  WROTE=1
  step "VoteHub 조사 보충"
  if python3 scripts/fetch_votehub_senate_polls.py >> "$LOGF" 2>&1; then
    python3 scripts/extract_daily_polls.py --from-json data/votehub_senate_polls.json --apply --candidates data/senate_polls_candidates_votehub.csv 2>&1 | tail -3 | tee -a "$LOGF" || true
  else
    step "! VoteHub 취득 실패(건너뜀)"
  fi
fi

# 0.6) 선거운동 트래커의 FEC 독립지출(공개 배포본 ads_fec.json, 트래커가 매일 09:30 KST 갱신) → 후보 카드
#      펀드레이징 행의 '우호 외부지출'. 실패하면 기존 파일 유지하고 계속 — 2026-10-24
WROTE=1
step "선거운동 트래커 외부지출"
python3 scripts/fetch_tracker_senate_ads.py 2>&1 | tee -a "$LOGF" || step "! 트래커 취득 실패(건너뜀 — 기존 파일 유지)"

# 1) 날짜별: 정리본 대조(하드 게이트) → 적재 → 조사 표. 정리본이 없으면 원문 전재, 원문도 없으면 건너뜀.
for DATE in $DATES; do
  RAW="$SRC_DIR/${DATE}_일일브리핑_KR.md"; DIGEST="$SRC_DIR/site/${DATE}_site_KR.md"
  if [ -f "$RAW" ]; then
    # 경고는 0으로 통과하되 검사 프로그램 자체가 실패하면 발행을 중단한다.
    python3 scripts/check_raw_briefing.py "$RAW" 2>&1 | tee -a "$LOGF" | tail -12 || {
      step "✗ 원문 점검 실행 실패 — 발행 중단"; exit 1; }
  fi
  if [ -f "$DIGEST" ]; then
    step "정리본 대조: site/$(basename "$DIGEST")"
    python3 scripts/check_site_digest.py "$RAW" "$DIGEST" 2>&1 | tee -a "$LOGF" | tail -20 || { step "✗ 정리본 대조 실패 — 발행 중단(정리본을 고친 뒤 재실행)"; exit 1; }
  else
    step "$DATE 정리본 없음 — 원문을 그대로 싣는다"
  fi
  step "적재 시작: $DATE"
  WROTE=1
  python3 scripts/ingest_senate_daily.py --date "$DATE"
  rc=$?
  if [ $rc -eq 2 ]; then step "$DATE 일일 브리핑 없음 — 건너뜀"; continue; fi
  [ $rc -eq 0 ] || { step "✗ 적재 실패(rc=$rc) — 중단"; exit 1; }
  step "여론조사 표 → senate_polls.csv ($DATE)"
  python3 scripts/extract_daily_polls.py --date "$DATE" --apply || echo "[daily] ! 조사 추출 실패(건너뜀 — CSV 미변경)"
done
LAST="$(echo $DATES | awk '{print $NF}')"; DATE="$LAST"

if git diff --quiet -- "$LOG" "$POLLS" "$LEDGER" "$TRACKER"; then
  step "로그·조사·장부 변경 없음(이미 적재된 날짜) — 종료"; exit 0
fi

# 1.5) 주별 스냅샷 — 조사가 반영된 뒤에 만든다. 평균 창이 실행일 기준이라 매일 바뀌므로
#      위 '변경 없음' 판정에는 넣지 않는다(넣으면 그 종료가 영영 안 걸림).
step "주별 스냅샷(build_race_snapshots.py)"
python3 scripts/build_race_snapshots.py 2>&1 | tee -a "$LOGF" || step "! 스냅샷 생성 실패(건너뜀 — 기존 파일 유지)"

if [ "${PD_CI:-0}" = "1" ]; then
  step "CI 모드 — 검증·렌더는 publish.yml 이 수행(여기서는 건너뜀)"
else
# 2) 데이터 검증 — 하드 게이트
step "데이터 검증(validate_data.R)"
Rscript scripts/validate_data.R || { step "✗ 데이터 검증 실패 — 발행 중단"; exit 1; }

# 3) 렌더 — 하드 게이트. 일일 로그는 states/ 9쪽 + dashboard 에만 실리지만,
#    CI가 전체를 다시 렌더하므로 로컬도 전체를 돌려 깨진 곳이 없는지 본다.
step "전체 렌더(quarto render) — 로컬 기준 약 70초"
#    Dropbox 밖 임시 클론에서 렌더한다(render_gate.sh). 단독 실행은 아래 §4가 커밋하는 네 파일의 변경만 얹고,
#    NO_COMMIT이면 주간 발행이 작업 트리째 커밋하므로 커밋 전 변경을 모두 얹는다.
if [ "${NO_COMMIT:-0}" = "1" ]; then scripts/render_gate.sh
else scripts/render_gate.sh "$LOG" "$POLLS" "$LEDGER" "$TRACKER"; fi || { step "✗ 렌더 실패 — 발행 중단"; exit 1; }
fi

if [ "${NO_COMMIT:-0}" = "1" ]; then
  step "NO_COMMIT — 적재·검증·렌더 완료, 커밋은 호출자(주간 발행)가 한다"
  exit 0
fi
if [ "${DRY_RUN:-0}" = "1" ]; then
  step "DRY_RUN — 커밋·push 생략. 변경 요약:"
  git --no-pager diff --stat -- "$LOG" "$POLLS" "$LEDGER" "$TRACKER" "$SNAPJ" "$SNAPD" | sed 's/^/    /'
  # 되돌려 놓는다 — 그냥 두면 다음 정식 실행이 '미커밋 변경' 가드에 걸린다.
  git checkout -- "$LOG" "$POLLS" "$LEDGER" "$TRACKER" "$SNAPJ" "$SNAPD" 2>/dev/null
  step "DRY_RUN — 작업트리 원복 완료"
  exit 0
fi

# 4) 커밋·push — 로그 + 조사 CSV 두 파일만
git add "$LOG" "$POLLS" "$LEDGER" "$TRACKER" "$SNAPJ" "$SNAPD"
NPOLL=$(git diff --cached --numstat -- "$POLLS" | awk '{print $1+0}')
NDAYS=$(echo $DATES | wc -w | tr -d ' ')
git commit -m "일일 자동 발행: 상원 일일 로그 ($DATE$([ "$NDAYS" -gt 1 ] && echo " 등 ${NDAYS}일"))${NPOLL:+ · 조사 +${NPOLL}행}" \
  -m "publish_daily.sh: _NIS senate_daily/<날짜>_일일브리핑_KR.md → data/senate_daily_log.json(일일 절) + state_ledger.json(주별 장부) + senate_polls.csv(고정 표 추출, 중복 제거). 날짜: $DATES" \
  || { echo "[daily] 커밋 실패"; exit 1; }
COMMITTED=1

step "origin/main rebase"
git fetch origin main -q && git rebase origin/main || {
  echo "[daily] rebase 충돌 — 수동 해결 필요(로컬 커밋 보존됨)"; exit 1; }

git push origin main && step "✅ 발행·배포 트리거 완료 ($DATE)" || { step "✗ push 실패"; exit 1; }
if [ "${PD_CI:-0}" = "1" ]; then
  # Actions 안에서 GITHUB_TOKEN 으로 push 한 커밋은 다른 워크플로를 깨우지 않는다 → 발행 워크플로를 직접 호출
  gh workflow run publish.yml --ref main && step "publish.yml 수동 트리거" || step "! publish.yml 트리거 실패 — Actions 탭에서 수동 실행 필요"
fi
