#!/usr/bin/env python3
"""이 사이트의 메뉴, 제목 띠, 바닥글과 선거 전에 쓴 쪽 위의 안내. _quarto.yml의 post-render가 부른다. 공통 틀은 quarto_look.py(정본 projects/US_Congress/site_common)."""
import json, os
from pathlib import Path
from quarto_look import apply

# 수집을 마치고 보관할 때 이 값 하나만 바꾼다. 예를 들어 "2027-01-03"을 넣으면 모든 쪽 위에 "수집 마침, 보관" 띠가 켜진다. 빈 글이면 띠가 없다.
ENDED = ""

ROOT = Path(__file__).resolve().parent.parent
res = json.loads((ROOT / "data/election_results.json").read_text(encoding="utf-8"))
SITE = Path(os.environ.get("QUARTO_PROJECT_OUTPUT_DIR") or ROOT / "_site")
WEEK = f'<a href="{{up}}{res["source"].replace(".qmd", ".html")}">12월 20일 주간호</a>'
DAY = lambda d: "{}년 {}월 {}일".format(*(int(x) for x in d.split("-")))

# 본문을 마지막으로 고친 날. 모두 11월 3일 선거 전이다. 본문을 선거 뒤 내용으로 고치면 그 줄을 지운다
WROTE = {"dashboard": "2026-10-05", "senate": "2026-10-05", "scenarios": "2026-08-06", "house": "2026-09-27", "governors": "2026-10-13",
         "redistricting": "2026-09-16", "dsa": "2026-09-25", "trade-canada": "2026-09-30", "trackers": "2026-08-12",
         "house/ny17": "2026-09-27", "house/pa01": "2026-09-27", "governors/or": "2026-10-13"}
ST = {"ak": 13, "ga": 13, "ia": 29, "ks": 29, "me": 13, "mi": 13, "nc": 9, "ne": 29, "nh": 19, "oh": 13, "tx": 13}
GV = {"ak": 13, "az": 13, "fl": 13, "ga": 13, "ia": 13, "ks": 13, "mi": 13, "nv": 13, "oh": 26, "tx": 13, "wi": 13}
MORE = {"dashboard": "등급은 선거 전 값입니다. 시장 가격은 결과가 나온 뒤에도 갱신한 값이라 예측으로 읽으면 안 됩니다. 결과는 {w}에 있습니다.",
        "senate": "상원은 민주 56석, 공화 44석이 됐습니다. 주별 결과는 {w}에 있습니다.",
        "scenarios": "상원은 민주 56석, 공화 44석이 됐습니다. 아래 시나리오 가운데 민주 다수가 실제 결과입니다. 시장 가격은 결과가 나온 뒤에도 갱신한 값이라 예측으로 읽으면 안 됩니다.",
        "house": "하원은 민주 260석, 공화 175석이 됐습니다. 자세한 결과는 {w}에 있습니다.",
        "governors": "주지사는 민주 30곳, 공화 20곳이 됐습니다. 주별 결과는 {w}에 있습니다.",
        "trackers": "표의 값은 그 뒤에도 갱신했고, 기준일은 표마다 적혀 있습니다.",
        "house/ny17": "선거에서는 민주당이 이겼고 롤러 의원이 당일 밤 승복했습니다(비공식, 11월 8일 주간호).",
        "house/pa01": "선거에서는 공화당 피츠패트릭 의원이 졌습니다(비공식, 11월 8일 주간호).",
        "governors/or": "이 주의 결과는 이 사이트 자료에서 확인하지 못했습니다."}


def note(up, bold, rest):
    return f'<p class="r-note m-was"><b>{bold}</b> {rest}</p>'.replace("{w}", WEEK).replace("{up}", up)


front = {f"{k}.html": note("../" * k.count("/"), f"본문은 선거 전인 {DAY(d)}에 썼습니다.", MORE.get(k, "그 뒤의 일은 들어 있지 않습니다.")) for k, d in WROTE.items()}
for sec, days, key, tail in (("states", ST, "senate", "선거 뒤 소식은 아래 일일 브리핑 탭에 있습니다."), ("governors", GV, "governors", "선거 뒤 소식은 아래 카드와 {w}에 있습니다.")):
    by = {x["id"]: x for x in res[key]}
    for st, d in days.items():
        x = by[st]
        gap = f'격차 {x["t"]}.' if x["t"] else x["x"] + "."
        front[f"{sec}/{st}.html"] = note("../", f'{x["r"]}, {x["who"]} 당선.', f'{gap} 본문은 선거 전인 2026년 10월 {d}일에 썼습니다. {tail}')

try:
    y, m, d = json.loads((ROOT / "status.json").read_text(encoding="utf-8"))["data_as_of"].split("-")
    asof = f"{int(y)}년 {int(m)}월 {int(d)}일까지"
except Exception:  # noqa: BLE001  기준일을 못 읽어도 매일 발행을 멈추지 않는다
    asof = ""
apply(SITE,
      menu=[("index.html", "한눈에 보기"), ("archive.html", "주간 브리핑"), ("national.html", "전국 환경"), ("senate.html", "상원"), ("house.html", "하원"),
            ("governors.html", "주지사"), ("korea-watch.html", "한국 관련")],
      foot='<span>기준일은 표마다 적었습니다. 예측시장 가격은 확률의 근사일 뿐입니다.</span>',
      title="2026 중간선거",
      heads={"index.html": ("2026 중간선거", asof, "11월 3일 선거의 결과와 그 뒤 의회, 주 정부, 한국 관련 소식을 한국어로 정리합니다")},
      front=front, ended=ENDED)
