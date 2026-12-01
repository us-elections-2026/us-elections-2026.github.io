#!/usr/bin/env python3
"""허브(us-elections-2026.github.io/hub.html)가 읽는 status.json을 쓴다 (2026-12-01).

data_as_of는 배포 시각이 아니라 이 사이트 자료의 기준일이다. 허브는 오늘(KST)과의 차이가
late_after_days를 넘으면 '자료 지연'으로 표시한다. 렌더를 막지 않도록 실패해도 0으로 끝난다.
"""
import datetime, glob, json, os

BASIS = "상원 일일 로그 기준일"
LATE_AFTER_DAYS = 2


def data_as_of():
    return json.load(open("data/senate_daily_log.json", encoding="utf-8"))["as_of"]


try:
    as_of = data_as_of()
except Exception as e:  # noqa: BLE001 — 상태 파일 때문에 렌더가 실패하면 안 된다
    print(f"[status] 기준일 계산 실패: {e}")
    as_of = None
status = {"data_as_of": as_of, "basis": BASIS, "late_after_days": LATE_AFTER_DAYS,
          "generated_at": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds")}
with open("status.json", "w", encoding="utf-8") as f:
    json.dump(status, f, ensure_ascii=False, indent=1)
print(f"[status] data_as_of={as_of}")
