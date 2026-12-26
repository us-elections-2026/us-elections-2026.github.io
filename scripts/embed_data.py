"""페이지가 따로 불러오는 데이터를 HTML 안에 넣는다(StatiCrypt로 함께 잠그기 위해).

us_legislature/tools/publish_public.py의 embed와 같은 방식이다. 데이터는 gzip+base64로 <head> 맨 앞에 넣고,
작은 스크립트가 fetch()와 내려받기 링크를 가로채 그 데이터로 답한다. 표준 라이브러리만 쓴다.
페이지마다 넣기에 너무 큰 검색 자료는 배포마다 새로 만든 열쇠로 AES-256-GCM 암호화해 .enc 파일로 두고,
열쇠만 잠긴 페이지 안에 넣는다(seal, node의 crypto 사용).
"""
import base64
import gzip
import json
import os
import re
import subprocess
from pathlib import Path

SHIM = """<script>(function(){
var E=JSON.parse(document.getElementById('embedded-data').textContent),M={};
function abs(u){return new URL(u,document.baseURI).href.split('#')[0].split('?')[0];}
Object.keys(E).forEach(function(k){M[abs(k)]=E[k];});
var f=window.fetch.bind(window);
function bytes(s){var b=atob(s),a=new Uint8Array(b.length);for(var i=0;i<b.length;i++)a[i]=b.charCodeAt(i);return a;}
function plain(u,e){if(e.gz)return Promise.resolve(bytes(e.gz));
return Promise.all([f(u+'.enc?v='+e.v).then(function(r){if(!r.ok)throw new Error(r.status);return r.arrayBuffer();}),
crypto.subtle.importKey('raw',bytes(e.key),'AES-GCM',false,['decrypt'])]).then(function(x){
return crypto.subtle.decrypt({name:'AES-GCM',iv:x[0].slice(0,12)},x[1],x[0].slice(12));});}
function open_(u){var e=M[u];return plain(u,e).then(function(a){
return new Response(new Blob([a]).stream().pipeThrough(new DecompressionStream('gzip')),{status:200,headers:{'Content-Type':e.type}});});}
window.fetch=function(u,o){var k;try{k=abs(u&&u.url||u);}catch(x){return f(u,o);}return M[k]?open_(k):f(u,o);};
window.addEventListener('click',function(ev){var a=ev.target&&ev.target.closest&&ev.target.closest('a[href]');if(!a)return;
var k=abs(a.href);if(!M[k])return;ev.preventDefault();open_(k).then(function(r){return r.blob();}).then(function(b){var l=document.createElement('a');
l.href=URL.createObjectURL(b);l.download=k.split('/').pop();document.body.appendChild(l);l.click();l.remove();});},true);
})();</script>"""
TYPES = {".json": "application/json", ".csv": "text/csv;charset=utf-8", ".geojson": "application/json"}


IMG = {".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".svg": "image/svg+xml", ".webp": "image/webp"}
SEAL_JS = """const c=require('crypto'),fs=require('fs');const [i,o]=process.argv.slice(1);const k=c.randomBytes(32),v=c.randomBytes(12);
const e=c.createCipheriv('aes-256-gcm',k,v);fs.writeFileSync(o,Buffer.concat([v,e.update(fs.readFileSync(i)),e.final(),e.getAuthTag()]));
process.stdout.write(k.toString('base64'));"""


def seal(f):
    """f를 압축하고 암호화해 f.enc로 바꾸고, 페이지에 넣을 열쇠 정보를 돌려준다."""
    f = Path(f)
    f.write_bytes(gzip.compress(f.read_bytes(), 9, mtime=0))
    key = subprocess.run(["node", "-e", SEAL_JS, str(f), f"{f}.enc"], check=True, capture_output=True, text=True).stdout
    f.unlink()
    enc = Path(f"{f}.enc").read_bytes()
    return {"type": TYPES[f.suffix], "key": key, "v": enc[:6].hex()}


def inline_images(page):
    """사이트 안의 <img src="파일">을 data: 주소로 바꾼다. 넣은 파일 목록을 돌려준다."""
    page, used = Path(page), set()

    def one(m):
        f = (page.parent / m.group(2)).resolve()
        if re.match(r"[a-z]+:|//|/", m.group(2)) or not f.is_file():
            return m.group(0)
        used.add(f)
        return f'{m.group(1)}data:{IMG[f.suffix.lower()]};base64,{base64.b64encode(f.read_bytes()).decode()}"'
    s = page.read_text(encoding="utf-8")
    t = re.sub(r'(<img\b[^>]*?\bsrc=")([^"]+)"', one, s)
    if t != s:
        page.write_text(t, encoding="utf-8")
    return used


def embed(page, files, sealed=None):
    """page(HTML 경로)에 files(경로 목록)를 넣는다. 페이지 안에서 부르는 상대 주소가 열쇠가 된다."""
    page = Path(page)
    data = {Path(os.path.relpath(f, page.parent)).as_posix(): v for f, v in (sealed or {}).items()}
    for f in files:
        f = Path(f)
        key = Path(os.path.relpath(f, page.parent)).as_posix()
        data[key] = {"type": TYPES.get(f.suffix, "application/octet-stream"),
                     "gz": base64.b64encode(gzip.compress(f.read_bytes(), 9, mtime=0)).decode()}
    blob = json.dumps(data, ensure_ascii=False, separators=(",", ":")).replace("</", "<\\/")
    s = page.read_text(encoding="utf-8")
    m = re.search(r"<head[^>]*>", s, re.I)
    if not m:
        raise SystemExit(f"<head> 없음: {page}")
    tag = f'<script type="application/json" id="embedded-data">{blob}</script>{SHIM}'
    page.write_text(s[:m.end()] + tag + s[m.end():], encoding="utf-8")


def inline_scripts(page, names):
    """<script src="이름">을 파일 내용으로 바꾼다(데이터가 든 .js용)."""
    page = Path(page)
    s = page.read_text(encoding="utf-8")
    for n in names:
        js = (page.parent / n).read_text(encoding="utf-8").replace("</script", "<\\/script")
        s, k = re.subn(r'<script src="' + re.escape(n) + r'(?:\?[^"]*)?"></script>', lambda _: f"<script>{js}</script>", s)
        if k != 1:
            raise SystemExit(f"{page}: {n} 스크립트 태그 {k}개")
    page.write_text(s, encoding="utf-8")


def main(site, allow, seal_search, rules, drop):
    """Quarto 산출물용. 검색(search.json)과 목록(listings.json) 자료, 그림, rules의 데이터를 페이지에 넣고 파일은 지운다.

    rules는 '페이지 글롭=데이터 글롭' 목록이고, 데이터 글롭의 {stem}은 페이지 이름으로 바뀐다.
    drop(글롭)에 맞는데 어느 페이지에도 쓰이지 않은 파일은 지운다. 남은 파일이 allow(정규식) 밖이면 실패한다. 새 데이터 파일이 평문으로 나가는 것을 막기 위해서다.
    """
    site = Path(site).resolve()
    files = [site / n for n in ("search.json", "listings.json") if (site / n).exists()]
    pages = sorted(p for p in site.rglob("*.html") if "site_libs" not in p.relative_to(site).parts)
    sealed = {}
    if seal_search and files:
        sealed = {site / "search.json": seal(site / "search.json")}
        files = [f for f in files if f.name != "search.json"]
    used = set(files)
    for p in pages:
        extra = [f for r in rules for pg, dg in [r.split("=")] if p in set(site.glob(pg))
                 for f in sorted(site.glob(dg.replace("{stem}", p.stem)))]
        used |= inline_images(p) | set(extra)
        quarto = "site_libs/" in p.read_text(encoding="utf-8")   # 허브처럼 따로 쓴 페이지에는 검색 자료가 필요 없다
        if extra or (quarto and (files or sealed)):
            embed(p, (files if quarto else []) + extra, sealed if quarto else {})
    for f in used | {f for d in drop for f in site.glob(d)}:
        f.unlink()
    left = [p.relative_to(site).as_posix() for p in site.rglob("*") if p.is_file() and p.suffix != ".html"]
    bad = [f for f in left if not re.fullmatch(r"site_libs/.*|search\.json\.enc|status\.json|robots\.txt|sitemap\.xml|\.nojekyll|" + allow, f)]
    if bad:
        raise SystemExit("평문으로 나갈 파일이 있어 멈춤\n  " + "\n  ".join(sorted(bad)))
    print(f"[embed] {len(pages)}쪽, 페이지 안에 넣고 지운 파일 {len(used)}개, 따로 암호화한 파일 {len(sealed)}개")


if __name__ == "__main__":
    import argparse
    a = argparse.ArgumentParser()
    a.add_argument("site")
    a.add_argument("--allow", default="", help="평문으로 두어도 되는 파일(정규식)")
    a.add_argument("--seal-search", action="store_true", help="검색 자료를 페이지마다 넣지 않고 따로 암호화")
    a.add_argument("--page", action="append", default=[], help="'페이지 글롭=데이터 글롭'")
    a.add_argument("--drop", action="append", default=[], help="쓰이지 않으면 지울 파일 글롭")
    x = a.parse_args()
    main(x.site, x.allow, x.seal_search, x.page, x.drop)
