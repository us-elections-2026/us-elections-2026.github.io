"""FEC 수집 스크립트 공용 — 응답 검사, 직전 값 읽기, 안전한 쓰기 (표준 라이브러리만).

원칙: 가져오지 못한 값은 빈 값으로 덮지 않고 직전 파일의 값을 그대로 둔다.
파일마다 기준일(as_of)이 하나뿐이라, 직전 값이 하나라도 섞이면 as_of를 올리지 않는다
(새로 받은 항목이 실제보다 오래돼 보일 수는 있어도, 묵은 값이 새 값처럼 보이지는 않는다).
"""
from __future__ import annotations  # 호스트 python3(3.9)의 `X | None` 힌트 호환
import json
import os
import sys


def results(d, field: str, first_page: bool = True) -> list[dict]:
    """응답의 results 목록. 모양이 어긋나면 ValueError(=취득 실패). 빈 목록은 정상 응답이다."""
    rows = d.get("results") if isinstance(d, dict) else None
    if not isinstance(rows, list) or not all(isinstance(r, dict) for r in rows):
        raise ValueError("응답 형식 오류: results 목록이 없음")
    if rows and not any(field in r for r in rows):
        raise ValueError(f"응답 형식 오류: {field} 필드가 없음")
    pg = d.get("pagination") or {}
    if first_page and not rows and pg.get("count") and pg.get("is_count_exact") is not False:
        raise ValueError("응답 형식 오류: 건수는 있는데 results가 비어 있음")
    return rows


def load_previous(path: str, group: str) -> dict:
    """직전 파일. 없거나 깨졌으면 빈 틀을 돌려준다."""
    try:
        with open(path, encoding="utf-8") as f:
            d = json.load(f)
        if isinstance(d.get(group), dict):
            return d
        raise ValueError(f"{group} 없음")
    except FileNotFoundError:
        pass
    except Exception as e:  # noqa: BLE001
        print(f"[warn] 직전 파일을 읽지 못함 {os.path.basename(path)}: {e}", file=sys.stderr)
    return {group: {}}


def save(path: str, out: dict, prev: dict, kept: list[str], missing: list[str], fetched: int, **dump) -> int:
    """직전 값 유지 내역을 로그에 남기고 저장한다. 하나도 못 받았으면 파일을 건드리지 않고 1을 돌려준다."""
    name = os.path.basename(path)
    if not fetched:
        print(f"[keep] {name}: 전부 취득 실패 → 파일을 바꾸지 않음(기준일 {prev.get('as_of')})", file=sys.stderr)
        return 1
    if missing:
        print(f"[warn] {name}: 취득 실패, 직전 값도 없어 비움 → {', '.join(missing)}", file=sys.stderr)
    if kept:
        out["as_of"] = prev.get("as_of")
        print(f"[keep] {name}: 취득 실패로 직전 값 유지 → {', '.join(kept)} (파일 기준일 {out['as_of']} 유지)", file=sys.stderr)
    text = json.dumps(out, ensure_ascii=False, **dump)
    tmp = path + ".tmp"
    try:
        with open(tmp, "w", encoding="utf-8") as f:
            f.write(text)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.remove(tmp)
    return 0
