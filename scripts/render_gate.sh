#!/bin/zsh
# 발행 전 렌더 게이트. Dropbox 밖 임시 클론에서 전체 렌더한다(publish_weekly.sh, publish_daily.sh 공용).
#   Dropbox(CloudStorage) 안에서는 quarto가 resources를 복사하다 PermissionDenied로 멈춘 적이 있다
#   (2026-12-14, data/pollster_series.json).
#
# 사용: 저장소 루트에서 scripts/render_gate.sh [파일 ...]
#   인자 없음: 커밋 전 변경(수정, 삭제, 추적 안 된 새 파일) 전부를 HEAD 위에 얹어 렌더한다.
#   파일 지정: 그 파일들의 변경만 얹는다(그 파일만 커밋하는 호출자용). 나머지는 HEAD 그대로다.
# gitignore 대상은 옮기지 않는다. 렌더에 쓰이지 않고(CI도 없이 렌더한다) 커밋되지도 않는다.
# _site/와 status.json도 클론 안에만 생기고 함께 지워진다.
# 별도 프로세스로 부를 것. 그래야 아래 trap이 호출자의 trap과 섞이지 않는다.
set -u
TMP="$(mktemp -d "${TMPDIR:-/tmp}/us-elections-render.XXXXXX")" || { echo "[render] 임시 폴더 생성 실패"; exit 1; }
trap 'rm -rf "$TMP"' EXIT
trap 'exit 129' HUP; trap 'exit 130' INT; trap 'exit 143' TERM
# --shared: 객체를 복사하거나 하드링크하지 않고 원래 저장소의 것을 읽기만 한다.
git clone -q --shared "$PWD" "$TMP/repo" \
  && git diff --name-only --no-renames -z HEAD -- "$@" > "$TMP/changed" \
  && git ls-files --others --exclude-standard -z -- "$@" >> "$TMP/changed" \
  || { echo "[render] 임시 클론 준비 실패"; exit 1; }
while IFS= read -r -d '' f; do
  dst="$TMP/repo/$f"
  if [ -f "$f" ] || [ -L "$f" ]; then mkdir -p "$(dirname "$dst")" && cp -pP "$f" "$dst"
  else rm -f "$dst"; fi || { echo "[render] 임시 클론에 변경 반영 실패: $f"; exit 1; }
done < "$TMP/changed"
echo "[render] 커밋 전 변경 $(tr -cd '\0' < "$TMP/changed" | wc -c | tr -d ' ')건을 임시 클론에 반영"
cd "$TMP/repo" && quarto render
