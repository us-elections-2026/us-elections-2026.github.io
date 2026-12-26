"""렌더가 끝난 Quarto 사이트(_site)의 모든 쪽에 미국 연구 사이트 공통 제목 띠와 메뉴를 얹는다. 2026 선거 사이트 네 곳이 함께 쓴다.
정본은 projects/US_Congress/site_common/quarto_look.py이고 각 저장소의 scripts/에는 사본을 둔다. 표준 라이브러리만 쓴다.
사이트마다 다른 값(메뉴, 바닥글, 첫 화면 제목, 보관 띠)은 scripts/look_site.py에 있고 _quarto.yml의 post-render가 그 파일을 부른다.
이미 얹은 쪽은 건너뛴다. 머리 부분을 찾지 못한 쪽은 옛 모양 그대로 두고 알리기만 한다. 모양 때문에 매일 갱신이 멈추면 안 되기 때문이다."""
import html, os, re
from pathlib import Path
HUB = "https://us-elections-2026.github.io/hub.html"


def ended_band(day):
    """보관 띠. day가 비어 있으면 아무것도 넣지 않는다."""
    if not day:
        return ""
    y, m, d = (int(x) for x in day.split("-"))
    return (f'<p class="r-ended" role="note"><b>수집 마침, 보관</b> {y}년 {m}월 {d}일로 자료 수집을 마쳤습니다. '
            '이 사이트는 그날까지 모은 자료이고 더 갱신하지 않습니다.</p>')


def side_list(s, rel):
    """왼쪽 막대의 쪽 목록을 묶음별 목록으로 옮긴다. 막대가 없는 사이트는 빈 글."""
    m = re.search(r'<nav id="quarto-sidebar".*?</nav>', s, re.S)
    if not m:
        return "", ""
    out, n = [], 0
    for a in re.finditer(r'<a ([^>]*)>\s*<span class="menu-text">(.*?)</span>\s*</a>', m[0], re.S):
        href = re.search(r'href="([^"]+)"', a[1])
        if "data-bs-toggle" in a[1] or not href:
            out.append(("h", a[2]))
        else:
            here = os.path.normpath(os.path.join(os.path.dirname(rel), href[1].split("#")[0])) == rel and "#" not in href[1]
            out.append(("a", f'<a href="{href[1]}"{" aria-current=page" if here else ""}>{a[2]}</a>')); n += 1
    groups, cur = [], None
    for k, t in out:
        if k == "h":
            cur = [t, []]; groups.append(cur)
        elif cur:
            cur[1].append(t)
    body = "".join(f"<div><b>{h}</b>{''.join(v)}</div>" for h, v in groups if v)
    return m[0], f'<details class="r-all"><summary>모든 쪽 {n}개</summary><div>{body}</div></details>'


def tables(s):
    """칸이 넷 이상인 글 표에 칸 이름을 달아 좁은 화면에서 한 줄씩 쌓이게 하고, 나머지 넓은 표는 표 안에서만 옆으로 밀리게 한다."""
    def one(m):
        t = m[0]
        head = re.search(r"<thead>(.*?)</thead>", t, re.S)
        names = [re.sub(r"<[^>]+>", "", x).strip() for x in re.findall(r"<th\b[^>]*>(.*?)</th>", head[1], re.S)] if head else []
        if len(names) < 4 or 'class="header"' not in t or "colspan" in t or "rowspan" in t:
            return f'<div class="r-wide">{t}</div>'

        def row(r):
            i = iter(names)
            return re.sub(r"<td\b", lambda _: f'<td data-l="{html.escape(html.unescape(next(i, "")), quote=True)}"', r[0])
        a, b = t.split("</thead>", 1)
        b = re.sub(r"<tr\b.*?</tr>", row, b, flags=re.S)
        a = re.sub(r'<table class="', '<table class="r-stack ', a, count=1)
        return f'<div class="r-wide">{a}</thead>{b}</div>'
    return re.sub(r"<table class=\"[^\"]*\bcaption-top\b[^\"]*\"(?:(?!<table).)*?</table>", one, s, flags=re.S)


def apply(site, menu, foot, title=None, heads=None, front=None, ended="", tone="election"):
    """menu [(파일, 이름)], foot 바닥글 HTML, title 첫 화면 제목, heads {쪽: (제목, 기준일, 설명)}, front {쪽: 본문 맨 위에 넣을 HTML}"""
    done = skip = 0
    for p in sorted(Path(site).rglob("*.html")):
        rel = p.relative_to(site).as_posix()
        s = p.read_text(encoding="utf-8")
        if rel.startswith("site_libs/") or 'class="r-top"' in s or 'id="quarto-header"' not in s:
            continue
        up = "../" * rel.count("/")
        head = re.search(r'<header id="quarto-header".*?</header>', s, re.S)
        block = re.search(r'<header id="title-block-header".*?</header>', s, re.S)
        main = re.search(r'<main[^>]*id="quarto-document-content"[^>]*>', s)
        if not (head and block and main and "<body class=\"" in s):
            print(f"[look] {rel}: 머리 부분을 찾지 못해 옛 모양으로 둠"); skip += 1
            continue
        get = lambda rx: (lambda m: m[1].strip() if m else "")(re.search(rx, block[0], re.S))
        h1, asof, sub = (heads or {}).get(rel) or (get(r"<h1[^>]*>(.*?)</h1>"), "", "")
        sub = sub or get(r'<p class="subtitle[^>]*>(.*?)</p>') or get(r'<div class="description">(.*?)</div>')
        asof = asof or (lambda d: d and f"{d} 발행")(get(r'<p class="date">(.*?)</p>'))
        find = re.search(r'<div id="quarto-search"[^>]*></div>', head[0])
        side, everything = side_list(s, rel)
        sec = rel.split("/")[0] if "/" in rel else ""
        now = next((f for f, _ in menu if f == rel), "") or next((f for f, _ in menu if sec and f in (sec + ".html", {"issues": "archive.html", "states": "senate.html", "korea": "korea-watch.html"}.get(sec))), "")
        nav = "".join(f'<a href="{up}{f}"{(" aria-current=page" if f == rel else " aria-current=true") if f == now else ""}>{n}</a>' for f, n in menu)
        top = (f'<div class="r-hub"><a href="{HUB}">← 미국 연구 허브</a>{f"<a href={chr(34)}{up}index.html{chr(34)}>{title}</a>" if title and rel != "index.html" else ""}</div>'
               f'<div class="r-top"><header class="r-head"><h1>{h1}</h1>' + (f"<p>{sub}</p>" if sub else "") + (f'<span class="r-asof">{asof}</span>' if asof else "")
               + f'</header><nav class="r-nav" aria-label="사이트 메뉴">{nav}{find[0] if find else ""}</nav>{everything}{ended_band(ended)}</div>')
        s = s.replace(block[0], "", 1).replace(head[0], top, 1)
        if side:
            s = s.replace(side, "", 1)
            s = re.sub(r'<div id="quarto-sidebar-glass"[^>]*></div>', "", s, count=1)
        s = re.sub(r'<body class="([^"]*)"', lambda m: '<body class="r ' + tone + " " + " ".join(c for c in m[1].split() if c not in ("nav-sidebar", "docked", "nav-fixed", "floating")) + '"', s, count=1)
        s = s.replace(main[0], main[0] + (front or {}).get(rel, ""), 1)
        s = re.sub(r'<footer class="footer">.*?</footer>', "", s, count=1, flags=re.S)
        s = tables(s).replace("</body>", f'<footer class="r-foot">{foot.replace("{up}", up)}<a href="{HUB}">미국 연구 허브</a></footer>\n</body>', 1)
        p.write_text(s, encoding="utf-8"); done += 1
    print(f"[look] {done}쪽에 새 모양, 옛 모양으로 둔 쪽 {skip}")
