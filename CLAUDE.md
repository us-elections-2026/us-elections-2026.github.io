# CLAUDE.md

이 파일은 Claude Code가 이 레포에서 작업할 때 따르는 프로젝트 지침이다.

## 프로젝트

한국 독자를 위한 **2026 미국 중간선거 주간 브리핑** 사이트. Quarto + GitHub Pages.
독자층은 **약간의 전문성을 갖춘 층**(NYT·538·Silver Bulletin을 직접 볼 수 있는 사람들).
따라서 속보 중계가 아니라 **해석·여론조사 리터러시·한국 정책 함의**로 차별화한다.
구성은 **데이터 약 50% / 분석 약 50%**.

## 아키텍처 (한 줄)

**발행 담당 머신은 Mac Studio(mini)로 고정한다** — 두 로컬 머신이 Dropbox로 같은 작업 사본을 공유하므로(아래 「금지·주의」①), `publish_weekly.sh`·launchd·API 키는 이 한 대에서만 돌린다. 다른 머신은 편집만 한다. 클라우드(Claude Code) 세션은 GitHub에서 별도 클론을 받아 쓰므로 Dropbox 사본과 무관하고, 결과는 git으로만 되돌린다.

```
Mac mini (수집 + 정규화 → data/ 에 JSON/CSV 커밋) → git push
  → GitHub Actions (Quarto render + R 실행) → gh-pages → Pages
```

요청 시점에 서버가 DB를 때리지 않는다. 모든 표는 **빌드 시점에 미리 계산**되어 정적 HTML로 굳는다.
데이터 표는 `data/`의 정규화 파일에서 렌더링되고, 분석은 마크다운(`.qmd` 프로즈)으로 쓴다.

## 디렉터리

- `_quarto.yml` — 사이트 설정. `execute-dir: project`(작업경로=루트 고정), `freeze: false`(데이터 변경 시 매 빌드 재계산).
- `R/helpers.R` — `data/` 로딩·정규화·`gt` 표 렌더링 헬퍼. **공개 함수 43개 전수**(2026-08-30 대조 — 종전 목록엔 20개만 적혀 있어 있는 헬퍼를 없는 줄 알고 중복 구현할 위험이 있었다):
  - **전국·예보·KPI**: `gt_forecast()` `gt_generic()` `gt_generic_spread()` `gt_approval()` `gt_national_econ()` `home_kpis()` `model_kpi()` `model_rating_counts()`
  - **상원**: `gt_senate()` `gt_senate_primaries()` `state_card_html()` `poll_trend_svg()` `gt_state_polls()` `gt_state_fec()` `state_money_html()` `gt_model_states()` `gt_model_scenarios()` `rating_tiles_html()` `holder_note_html()` `us_tile_map_html()` `rating_matrix_html()` `gt_senate_rating_sources()` `gt_cook_tossups()` `candidate_cards_html()` `primary_cards_html()`
  - **하원**: `house_cook_bar_html()` `gt_house_races()`
  - **주지사**: `gt_governor_races()` `governor_card_html()` `gt_governor_polls()` `gt_governor_primaries()` `gt_governor_sources()` `governor_cards_html()` `governor_money_html()` `governor_history_html()` · (2026-10-13 추가) `governor_competitive_states()` `gt_governor_watch()` `governor_rating_trail_html()` `governor_timeline_md()` + 상수 `GOV_FOCUS`(경합 roster 정본)
  - **시장·재획정·기타**: `kalshi_control_html()` `gt_kalshi_races()` `gt_redistricting_states()` `gt_redistricting_pres()` `svg_redistricting_bar()` `svg_redistricting_dumbbell()` `gt_state_legislatures()` `gt_korea_watch()` `gt_polls_log()`
- `index.qmd` — 홈(상원 전망 요약 KPI + 환경 스냅샷 + 이슈 listing). `trackers.qmd` — 최신 표 모음. `senate.qmd` — 경합주 표. `dashboard.qmd` — ★ 자체 모델 대시보드. `about.qmd` — evergreen 소개.
- `dashboard.qmd` + `assets/dashboard.{js,css}` — 인터랙티브 대시보드(Chart.js). `data/model_dashboard.json`을 런타임 `fetch`로 읽어 KPI·확률차트·시나리오·주별카드·타임라인 렌더. ⚠️ **JS 비활성 환경 폴백은 현재 끊겨 있다(2026-08-29 확인)** — `gt_model_scenarios()`는 `scenarios.qmd`에서 쓰이지만 `gt_model_states()`는 어느 `.qmd`에서도 호출되지 않아, `dashboard.html`은 `#dash-kpis`·`#dash-scenarios`·`#dash-states`·`#dash-timeline`·`#dash-stamp`·`#dash-note` 여섯 컨테이너를 **빈 채로 출고**한다(JS가 채운다). 복구는 아래 TODO 참조. 산문 수치는 2026-08-29부터 인라인 R로 `data/`에서 읽는다 — **손으로 박지 말 것**(8/6자 값이 5주간 남아 같은 페이지 표와 어긋난 전력). **데이터 갱신 = `data/model_dashboard.json` 한 파일만 편집 → push → 자동 재빌드.** `fetch` 대상이라 `_quarto.yml`의 `project.resources`에 등록돼 있어야 `_site/`로 복사됨.
- `states/{ga,mi,nh,me,nc,tx,oh,ak,ia}.qmd` — 경합주 9곳 State Focus 페이지(`gt_state_detail()` 카드 + 프로즈). 민주 수성 3(GA·MI·NH) + 공화 표적 6(ME·NC·TX·OH·AK·IA). 주 추가/제외는 사람이 결정한다 — **IA는 2026-08-08 편입**(Inside Elections 하향 + Fox 조사 튜렉 우위 + Q2 모금 역전). **탭 구조(2026-09-25 전환)**: 9쪽 모두 `::::: {.panel-tabset}` 안에 **7개 탭**을 이 순서로 둔다 — 주 개요(레이스 카드·그림 + 도입 + `.summary` + 주 개요 본문) · 후보자(`candidate_cards_html` + 경선 절 + `### roll-call / 입법 관심사`) · 선거 제도 · 일일 브리핑 · 최신 여론조사 · 펀드레이징 · 한국 함의. 탭 제목이 목차를 대신하므로 frontmatter에 `toc: false`. 절 번호(1.~7.)는 탭 이름이 순서를 보여주므로 뺐다. 새 내용을 넣을 때는 해당 탭의 `## ` 아래에 `### ` 이하로 넣는다(`## `를 새로 만들면 탭이 하나 늘어난다). 그림 아래 안내 문장은 제거했고 기준일 스탬프만 남겼다(같은 쪽 다른 절로 보내던 링크가 탭에서는 무의미). 주지사 State Focus 12쪽도 2026-10-13 탭 구조로 전환(아래 `governors/` 항목). ※ 이 항목의 "9곳"은 NE·KS 편입(2026-10-05) 전 표기다 — 현재 `states/`는 11쪽이며 탭도 「배경」이 더해져 8개다.
  **탭별 일일 갱신 블록(2026-09-25)**: 정리본 v1.1의 주별 태그 줄(여론조사·자금·로컬·주 함의)을 `ingest_senate_daily.py`가 `data/state_ledger.json`(주별 장부, 같은 문장은 한 번)으로 옮기고, `state_ledger_md("<주>", cat)`가 탭에 날짜별 목록으로 싣는다 — 주 개요(`state_today_md` 「오늘의 판세」 + `### 로컬 상황 — 일일 기록`) · 최신 여론조사(`### 조사 동향 — 일일 기록`) · 펀드레이징(`### 자금 투입·지출 — 일일 기록`). 손으로 쓴 도입·요약 상자·해설은 그대로 두고 그 아래에 자동 블록이 붙는 구조라, 낡은 수기 문장은 사람이 고쳐야 한다.
  **「일일 브리핑」 절(2026-09-17 신설)**: 카드·요약 상자 아래, `## 1. 주 개요` 앞에 `daily_log_md("<주>")`가 `data/senate_daily_log.json`에서 그날의 「주별 뉴스」 소절을 전재한다(최근 14일, 첫날 펼침·나머지 접힘). `dashboard.qmd`에는 같은 헬퍼의 `"SENATE"` 범위(도입 문단 + 핵심 요약·새 조사 접힘)가 들어간다. 원천은 `_NIS` 상원 일일 브리핑 KR이며 `scripts/ingest_senate_daily.py`가 추출, **`scripts/publish_daily.sh`(Cowork 10:15 KST)가 매일 발행**한다. 이 절은 다체(STYLE.md 예외)이고 프로즈 점검 대상이 아니다.
- `issues/YYYY-MM-DD.qmd` — 주간 호. 데이터(PART 1)는 함수 렌더링, 분석(PART 2)은 프로즈. 사이드바에는 `archive.qmd`(listing 페이지)만 노출 — 개별 호 자동 등재(auto)는 사이드바 비대화 문제로 제거(2026-06-11). 홈 listing은 유지.
- `house.qmd` — ★ 하원. 맨 위 **Cook 등급 가로 누적 막대**(`house_cook_bar_html()`, `data/house_cook_ratings.json` — 7개 카테고리 의석수, 색은 270towin 원본 팔레트, 218 과반선·범례 포함. **자동 취득**(2026-08-03 전환): `scripts/fetch_cook_house.py`가 270towin에서 파싱해 이 파일을 쓰고, `publish_weekly.sh` §1.5가 호출한다 — 손으로 옮기지 말 것. Solid는 토플라인−Likely−Lean 역산, 합계 435 검증) + 경합구 트래커(`gt_house_races()`, `data/house_races.json`, Cook 토스업 상시 + Lean 주간 관리 2단 구조).
- `governors.qmd` — ★ 주지사(36개 주). 경합 12주(Cook·Sabato·IE 중 1곳 이상 Toss-up/Lean/Tilt) 표·등급 변동 이력·**감시 주 표**(`gt_governor_watch()`, Likely만 있는 주 — ME 등은 상원 페이지로 링크)·기관 비교(행=주)·Kalshi 원가격·경선 캘린더·주목 레이스·주별 페이지 목록. 후보 카드는 2026-10-13부터 주별 페이지에만 싣는다.
- `governors/{az,ga,oh,mi,wi,nv,ia,ks,ak,tx,fl,or}.qmd` — ★ **주지사 State Focus 12주**(2026-08-12 8주 신설 → 2026-10-13 AK·FL·OR·TX 편입·탭 전환). roster 정본은 `R/helpers.R`의 `GOV_FOCUS` — 주를 넣고 뺄 때는 이 상수·`governors/<주>.qmd`·`_quarto.yml` 사이드바·`governor_races/candidates/primaries` 를 함께 바꾸고 `validate_data.R`의 집합 일치 검사로 확인한다(편입 판단은 사람). 탭: 주 개요(카드·요약·`governor_rating_trail_html()`) · 후보자 · 경과 기록(`governor_timeline_md()`) · 여론조사 · 자금 · (상원 페이지 없는 AZ·WI·NV·FL·OR만) 배경·제도 · 한국 함의. **상원 State Focus가 있는 주(GA·MI·OH·IA·KS·TX·AK)는 배경·선거 제도·주의회를 다시 쓰지 않고 상원 페이지로 링크**(상원 쪽 「주지사·주의회」 소절 끝에도 역링크 1줄). 산문에는 날짜가 지나면 틀리는 등급·시장가를 박지 않는다(카드가 데이터에서 그림). 데이터는 `governor_races.json`·`governor_polls.csv`(전 행 원문 URL)·`governor_primaries.json`·`governor_timeline.json`(모두 수동, 원천 _NIS 주정부 브리핑). 자금은 주(州) 선관위 신고 기준 — FEC 자동 취득 없음. 계획·검토 기록: `_NIS/2026_senate_election/2026_midterm_outlook/site_publish/governors_expansion_plan_2026-10-13.md`.
- `redistricting.qmd` — ★ 재획정 설명 페이지(한국 독자용 evergreen). ①제도·②배경·③17주 현황·④지도비교·⑤지역구Δ. `data/redistricting_states.json`(17주)·`data/redistricting_pres.json`(지역구 신·구 마진). 헬퍼: `gt_redistricting_states()`·`gt_redistricting_pres()`·`svg_redistricting_bar()`.
- `national.qmd` — ★ 전국 환경(지지율·제너릭 밸럿·경제·외교). `scenarios.qmd` — ★ 상원 시나리오(소수/50:50/다수, tipping-point, 한국 함의). `methodology.qmd` — ★ 방법론(수치 3종 구분·모델 개요·여론조사 리터러시). `korea-watch.qmd` — ★ Korea Watch(`gt_korea_watch()`, `data/korea_watch.csv`). 하위 페이지 `korea/fact-sheet.qmd`(한미 조인트 팩트시트, `korea_jfs_md()`)·`korea/plants.qmd`(한국 기업 미국 공장과 2026 선거, Leaflet 지도 `korea_plants_map_html(base = "../")` + `assets/korea_plants_map.js`) — 2026-10-14 신설·같은 날 별도 페이지로 분리. 자료와 규칙은 `data/korea/README.md`.
- `data/` — ★ 정규화 데이터. Mac mini가 여기에 커밋한다. `forecast.json` `generic_ballot.json` `approval.json` `senate_races.json` `senate_primaries.json` `model_dashboard.json` `polls_log.csv` `house_races.json` `house_cook_ratings.json` `house_cook_districts.json` `kalshi_prices.json` `ddhq_forecast.json`·`rtwh_forecast.json`(외부 모델 확률, 자동) `senate_ratings_feed.json`·`governor_ratings.json`(등급 피드, 자동) `senate_primaries.json`·`governor_primaries.json`(경선 캘린더, 수동) `candidates.json`(상원 후보 프로필·status=nominee|primary)·`governor_candidates.json`(주지사 경합 12주 26명 — 동일 스키마+`office`, `governors.qmd#candidates`가 소비, 수동) `governor_races.json`·`governor_polls.csv`·`governor_timeline.json`(주지사 State Focus 데이터, 수동 — 보류 조사는 비발행 `governor_polls_candidates.csv`) `senate_polls.csv`(모델 입력) `model_v0.json`(자체 모델 산출) `approval_polls.csv`·`generic_polls.csv`·`pollster_series.json`(개별 조사 원자료, 자동) `rating_history.json` `state_legislatures.json`(수동) `korea_watch.csv`(스키마 고정: date,type,actor,affiliation,state_or_district,event,detail,race_link,significance,source_url). `data/history/<YYYY-MM-DD>/` — 주간 스냅샷(delta 추적).
- **집계값과 개별 조사는 다른 층이다** — `approval.json`·`generic_ballot.json`은 **집계기관의 평균**(Silver Bulletin 등), `approval_polls.csv`·`generic_polls.csv`·`pollster_series.json`은 그 평균에 들어간 **개별 조사 원자료**다(`scripts/fetch_pollster_polls.py`, VoteHub 공개 API·인증 불필요). 두 층은 산출 방식이 달라 값이 다르고, **원천 피드가 실시간이 아니라 개별 조사 쪽이 수 주 이르다** — `national.qmd`의 조사기관별 절은 최신값이 아니라 **기관 간 분산**을 읽는 용도이며 페이지에 callout으로 명시돼 있다. 하우스 이펙트는 21일 중심 이동평균 대비 평균 잔차이고, 부호의 뜻이 지표마다 반대다(순지지도 +=트럼프에 후함 / 일반투표 +=민주 우위 → **막대 색을 지표별로 뒤집어 칠한다**).
- **주간 스냅샷은 `scripts/publish_weekly.sh` §4.5**가 남긴다 — 검증·렌더를 통과한 `data/*`를 `data/history/<날짜>/`로 보관하고 주간 발행 커밋에 함께 실린다. `scripts/snapshot_and_publish.sh` + `com.us-elections.snapshot.plist`는 **수동 실행 전용**이며 launchd에 걸지 않는다(2026-08-13 확인: plist가 설치된 적이 없어 한 번도 실행되지 않았고, 스냅샷이 2026-06-08 1건에 머물러 delta 추적이 막혀 있었다 — 실행이 커밋으로 증명되는 주간 경로에 편입). 데이터 수치 갱신 자체는 수동 편집이 주도.
- `scripts/fetch_national_econ.py` — FRED API(`FRED_API_KEY` env — 키는 `~/.claude/settings.json`의 `env`에 저장됨, 2026-06-11 유효성 확인. **키를 레포에 커밋 금지**) → `data/national_econ.json`(CPI YoY·실업률·미시간 심리). `gt_national_econ()`이 렌더, 파일 없으면 안내문 렌더(빌드 안전). `scripts/fetch_fec_fundraising.py` — FEC API(`FEC_API_KEY` env — 키는 `~/.claude/settings.json`의 `env`에 저장됨, 2026-06-11 유효성 확인. **키를 레포에 커밋 금지**) → `data/fec_fundraising.json` 스테이징(단위 $M). 각 주 State Focus의 분기 신고 표는 `gt_state_fec()`가 이 파일에서 자동 렌더(2026-08-12 전환 — 종전에는 각 주 페이지에 Q1 표를 손으로 박아 둬 갱신되지 않았다). senate_races.json의 요약 상자 반영은 여전히 수동 병합(편집 통제).
- `scripts/publish_daily.sh --catchup` — 로그 as_of 다음 날부터 오늘까지 정리본/원문이 있는 날짜를 한 번에 적재·발행(2026-09-25). `publish_weekly.sh` 1.9단계가 `NO_COMMIT=1`로 호출해 **10:15 일일 발행이 빠진 날을 일요일 주간 발행이 대신 싣는다**. 여러 날짜를 인자로 줄 수도 있다.
- `scripts/check_site_digest.py` — **정리본↔원문 대조 게이트**(2026-09-21). 10:15 Cowork 작업이 원문을 압축한 `senate_daily/site/<날짜>_site_KR.md`의 모든 숫자가 원문에 있는지·9주 소절 네 요소(판세·이월·주 함의)·조사 표 헤더·분량 상한을 확인. 실패면 `publish_daily.sh`가 중단. 수집(07:00, v2.7)은 제약 없이 넓게, 정리는 발행 때만 — 정리본 규칙의 정본은 `_NIS/…/pipeline_prompts/상원_일일_사이트정리_프롬프트.md`.
- `scripts/extract_daily_polls.py` — **일일 → `senate_polls.csv` 자동 append**(2026-09-17). 정리본(없으면 원문)의 고정 표를 파싱, 같은 조사는 한 행(중복 제거), 날짜·%·URL 미확인은 `senate_polls_candidates.csv`에만. `--from-json`은 LLM 추출 JSON 소급 병합용. 주간 (8)단계는 pending 보완 역할로 축소.
- `scripts/ingest_senate_daily.py` + `scripts/publish_daily.sh` — **일일 발행 경로**(2026-09-17). 상원 일일 브리핑 KR → `data/senate_daily_log.json`(같은 날짜 덮어씀) → 검증·전체 렌더(하드 게이트) → 로그 한 파일만 커밋·push. 그날 파일이 없으면 '발행 없음'으로 정상 종료하고 결손을 채우지 않는다. 주간 발행(`publish_weekly.sh`)과는 독립이며 둘 다 계속 돈다.
- `scripts/fetch_kalshi_prices.py` — **예측시장 원가격**(Kalshi 공개 API, 인증 불필요) → `data/kalshi_prices.json`. 상원 다수 계약(CONTROLS-2026)·상원 35·주지사 35개 레이스의 마지막 체결가. **270towin의 '등급 환산값'을 쓰지 말 것** — 91¢가 "Solid D"로 보여 전문가 등급과 구분되지 않는다. **Kalshi 티커는 신뢰 금지**: 사이클 접미사가 주마다 다르고(GA `-26`/KS `-27`/NH `-28`), 주 약자가 틀린 것도 있다(`SENATELA-26`의 실제 대상은 켄터키). 주는 `rules_primary`, 사이클은 `expected_expiration`으로 각각 판정한다.
- **270toWin의 '의회 다수 확률' 위젯은 모델이 아니라 Kalshi 시장이다** (2026-08-06 확인) — `Which Party Will Control the Senate?` 블록은 `kalshi-logo`·"most recent 'yes' trade"를 명시한 예측시장 위젯이다. 이를 '270toWin 컨센서스 모델 확률'로 인용하면 **시장 수치를 모델로 오기재**하게 된다. 같은 페이지의 주별 % 열(`kalshi_price`)도 시장가다. 등급 지도(consensus map_string)와는 완전히 별개.
- **270towin map_string 코드표** (정본: `https://www.270towin.com/js/maps/map.class.js`의 `mapCodeRatings`) — `0`=Toss-up `1`=Solid D `2`=Solid R `3`=Likely D `4`=Likely R `5`=Lean D `6`=Lean R `7`=Independent `8`=split `9`=미선거 `a`=**Tilt D** `b`=**Tilt R** `c`/`d`/`e`=당선(D/R/I) `f`=결선. Tilt는 Lean보다 좁은 등급으로 Inside Elections·RaceToTheWH·Kalshi가 쓴다(Cook·Sabato는 미사용). **정렬 검증은 양방향으로**: 선거석이 9가 아닌지 + 비선거석이 9인지 둘 다 봐야 다른 종류의 지도를 오독하지 않는다(2026-08-05 Split Ticket 사례).
- `theme/custom.scss` — 테마. `.github/workflows/publish.yml` — 배포(R 패키지 + apt 빌드 의존성).

## 명령

```bash
quarto preview        # 로컬 미리보기(자동 새로고침)
quarto render         # 전체 빌드
Rscript -e 'install.packages(c("jsonlite","dplyr","gt","readr"))'   # 최초 1회
```

배포: `main`에 push → Actions가 `gh-pages` 생성·배포. (Pages Source=`gh-pages`는 GitHub 웹 UI에서 1회 수동 설정.)
배포 직전에 Actions가 `scripts/encrypt_site.sh`로 `hub.html`을 포함한 모든 HTML을 잠근다(README 잠금 절). 이 단계를 빼거나 건너뛰지 않는다. 페이지가 새 데이터 파일을 fetch하게 되면 그 스크립트의 `--page`에 더한다.

## 편집 3원칙 (불변)

1. **정규화(comparability)** — 기관마다 다른 등급·표본을 한 기준으로. 마진은 항상 "양수=민주 우위"(`D+` / `R+`).
2. **변화추적(delta)** — 모든 표에 "지난 주 대비" 자리를 둔다. 자동화하려면 직전 스냅샷을 `data/history/YYYY-MM-DD/`에 보관하고 (이번 값 − 지난 값)을 `*_delta`에 기록.
3. **출처라벨(provenance)** — `type`(market/model/rating/aggregate), `population`(A/RV/LV), 기준일(`*_as_of`)을 항상 보존.

## 금지·주의 (중요)

- **두 대의 로컬 머신이 Dropbox로 같은 작업 사본을 공유한다.** 이 구조에서 나오는 두 가지 함정:
  ① **Dropbox 충돌 사본이 라이브로 나갈 수 있다** — `publish_weekly.sh` §5는 `git add data/ issues/ states/ ./*.qmd`로 디렉터리째 스테이징하고 `_quarto.yml`의 `render:`는 `"*.qmd"` 같은 glob이다. 그래서 `senate (Woo's conflicted copy 2026-08-20).qmd` 하나가 생기면 스테이징→커밋→push→CI 렌더를 그대로 통과해 **낡은 중복 페이지가 공개된다**(문법이 정상이라 렌더도 검증도 오류로 보지 않는다). 2026-08-20 3중 방어 추가: `.gitignore` 패턴 · `_quarto.yml` 부정 glob · `publish_weekly.sh` 시작 시 하드 게이트.
  ② **머신 종속 상태를 근거로 진단하지 말 것** — launchd plist·cron·로컬 캐시·로그 디렉터리는 한 머신에만 존재할 수 있다. "설치된 적 없음/실행된 적 없음"은 **커밋 이력으로 확인될 때만** 유효하다(스냅샷 건이 그 예다 — 파일시스템이 아니라 `data/history/`가 1건에 머문 사실이 근거였다).
  ③ **동시 발행 — 세션 초반의 상태 확인은 몇 시간이면 낡는다.** 이 사본에는 사람·에이전트 말고 **Cowork 예약 작업**이라는 실행 주체가 있고, 주간 루틴이 일요일 밤 통합주간을 만든 뒤 **이튿날 새벽에 발행((7)(8)(9))까지 끝낸다**. 따라서 `issues/`·`data/`에 **쓰기 직전에 `git log --oneline -3`과 `git status`를 다시 확인한다.** 실행 여부는 파일 존재가 아니라 **커밋과 Actions 이력**으로 판정한다 — 중간 산출물(통합주간)만 있고 최종 산출물(issue)이 없다고 해서 발행 단계가 미실행인 것은 아니다. 겹쳤을 때는 **발행본이 정본**이며 덮어쓰지 않는다. 미커밋 편집을 오래 남기지 말 것(위 ①의 디렉터리째 `git add`에 실려 나간다). 또한 **작업 사본을 `main`이 아닌 브랜치에 두고 나오지 말 것** — `publish_weekly.sh`·`publish_issue.sh`가 `main`이 아니면 중단하므로 다음 자동 발행이 통째로 실패한다. (2026-08-24 실측: 00:34 `issues/2026-08-17.qmd` 부재를 확인하고 대신 작성했으나 06:30에 루틴이 같은 작업을 완주(`47cacec`)해, 이미 발행된 파일을 덮어썼다. `git checkout`으로 복구, 커밋·push 전이라 라이브 영향은 없었다.)
  발행 스크립트의 레포 경로는 하드코딩을 걷어내고 스크립트 위치에서 유도한다(`US_ELECTIONS_REPO`로 덮어쓰기 가능).
- **추정치로 빈 칸을 채우지 말 것.** 모르는 값은 `null`로 두고 표에서는 `—` 또는 `【수집】` 슬롯으로 렌더링한다. 전문 독자에게 staleness·오류가 가장 큰 평판 리스크다.
- **예측시장 가격은 확률의 근사일 뿐**이며 확률 자체가 아니다(유동성·편향 섞임).
- **등급(Toss Up/Lean)은 확률이 아니다.** 모델·시장과 같은 잣대로 비교하지 말 것(표에서 `종류` 열로 구분).
- 모든 데이터 표에 **기준 시각 스탬프**를 노출한다. 단일 조사보다 **집계 평균·추세**를 우선한다.
- 새 데이터 칼럼을 추가·변경할 땐 **스키마 일관성**을 유지해 시계열 비교가 깨지지 않게 한다(열 정의를 함부로 바꾸지 말 것).
- 작업은 항상 **로컬 `quarto render`로 검증한 뒤** 커밋한다.

## 작성 톤

한국어. 미국 정치 배경지식을 전제하지 않되, 전문 독자를 지루하게 만들지 않는 깊이. 영문 고유명사는 그대로(예: Ossoff, Cook Political). 과장·단정 회피, 불확실성은 정직하게 표시.

## 현재 미완 (TODO)

### 긴급 (날짜 임박)
- **[2026-08-30 주간 발행 때 처리] `dashboard.qmd` JS 비활성 폴백 복구** — `gt_model_states()`가 정의(`R/helpers.R:532`)만 있고 호출처가 없어 대시보드의 여섯 컨테이너가 빈 채로 출고된다(위 `dashboard.qmd` 항목 참조). `scenarios.qmd:20`이 쓰는 `gt_model_scenarios()`는 정상이므로 **대상은 `gt_model_states()` 하나**. 주의: JS가 켜진 환경에서는 JS 렌더 결과와 **이중 표시**되므로, 단순 호출 추가가 아니라 `.d-none`/`<noscript>`류로 한쪽만 보이게 하는 처리가 함께 필요하다. 사용자 지시로 8/30 발행 사이클에 배정(2026-08-29).
- ~~`actions/checkout@v4` Node 24 대응~~ — ✅ 완료(2026-06-11)
- ~~GA 결선(6/16) 후 데이터 갱신~~ — ✅ 완료(2026-08-30 대조 확인): `senate_primaries` 결선 '완료'(Collins 55.5–Dooley 44.5) · `senate_races`/`model_dashboard` 모두 Ossoff vs Collins 대진 반영 · `states/ga.qmd` 결선 서술 반영

### 콘텐츠
- ~~`states/me.qmd` Platner 77.7% 업데이트~~ — ✅ 반영됨
- ~~`house.qmd` 주목 레이스 카드·`house_races.json` margin/sabato/status 채우기~~ — ✅ 완료(2026-06-14): 18구 전 필드·주목 카드 7개·AZ-01/ME-02/NE-02 공석 정정
- ~~`korea-watch.qmd` 인물 명단~~ — ✅ 완료(2026-06-14): 16행 DB + 법안/인물 표
- ~~`states/nc.qmd`·`states/ak.qmd`·`states/oh.qmd` 슬롯 채우기~~ — ✅ 완료(2026-06-14): 8주 전부 6섹션 표준화
- ~~`about.qmd` evergreen 소개 실제 콘텐츠~~ — ✅ 완료(2026-08-30 확인): 4개 절(중간선거란·의회 구조·한국 독자에게 중요한 이유·여론조사 읽는 법), 플레이스홀더 0건
- ⚠️ **`data/model_dashboard.json`의 `prob`는 사람이 입력하지 않는다** — 종전 이 자리에 "모델 확률은 사람이 입력"이라고 적혀 있었으나 **2026-08-06부터 규칙이 반대로 바뀌었다**(2026-08-30 정정). 각 주 `prob` = `kalshi_prices.json`의 `senate.<주>.dem`(¢)을 반올림한 **시장 원가격 전재**이고, 시장이 없는 주만 `null`이다. 대시보드 JS가 이 값을 "시장가 민주 N%"로 렌더하므로 **등급·조사를 가중한 추정치를 넣으면 라벨과 내용이 어긋난다.** 현재 9개 주 전부 Kalshi 원가격과 일치하고 `null`은 0개다. 같은 이유로 `dem_majority_prob`도 `senate_control.dem` 전재이며, 모델 확률(RtWH·DDHQ)은 `scenarios[]`에만 넣는다.
- `data/trends.json` — 일반투표 결측 8개 주(3/23·3/30·4/6·4/20·4/27·5/4·5/11·5/18) RealClearPolling 소급 보강. **주의: `trump_net`의 4/13 결측은 보강 대상이 아니다** — 어느 출처에도 없는 파생값으로 확인돼 2026-08-12 대조에서 의도적으로 `null` 처리한 것이다(`data/trends_verification.md`).

### 데이터 플래그 (홈 유의사항 callout에 공개)
- Barrett(MI-07) Korea Caucus 1차 출처 미검증 (재확인 필요) — **유효**: `korea-watch.qmd`가 멤버로 단정 서술 중이고 홈 callout이 미검증으로 공개 중
- ~~Platner 6/9 경선 77.7% 최종 인증치 미독립검증~~ — 무효화(2026-08-30): Platner는 7/10 사퇴하고 Jackson이 지명자이며, **`77.7`이라는 수치가 사이트 어디에도 남아 있지 않다**(전수 grep 0건). 검증할 대상이 없어진 플래그
- FEC 일부 수치 보도 기반

### 자동화
- ~~launchd 주간 스냅샷 활성화~~ — ✅ **`publish_weekly.sh` §4.5로 편입**(2026-08-13). 종전 기재("수집 파이프라인 스케줄러로 대체, 매일 09:00")는 **사실이 아니었다** — ⓐ 그 plist(`com.us-elections.pipeline.plist`)는 `.disabled`로 비활성 상태이고 ⓑ `run_pipeline.sh`는 애초에 스냅샷을 하지 않는다(헤드리스 Claude로 브리핑을 쓰는 별개 파이프라인). 스냅샷은 2026-06-08 1건에서 멈춰 있었다.
- `data/*`의 `*_delta` 자동화 — 스냅샷 경로가 복구됐으므로(위) 2주치가 쌓이면 delta 계산 스크립트 추가 가능. **선행 조건이었던 "스냅샷이 쌓이지 않는 문제"는 해소됨.**

### 선택
- 예보 종합표 모델 수치 — **RacetotheWH는 자동 취득으로 해소**(`scripts/fetch_rtwh_forecast.py`, Infogram 라이브 시계열). **남은 것은 Silver Bulletin 본선 확률**로, 의석 표가 유료 구간이라 자동 취득 경로가 없다
- 뉴스레터 배포 채널 분리(Pages는 이메일 발송 불가 → Buttondown/Substack 등)
- `korea_watch_db.csv` 매일 append → 중복 누적 가능성 — dedup 래퍼 추가 검토
