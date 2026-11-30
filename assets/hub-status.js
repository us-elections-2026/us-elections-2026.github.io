// hub.html 상태 줄: 각 저장소의 마지막 GitHub Pages 배포 시각을 읽어 표시한다.
// 비인증 GitHub API는 IP당 시간당 60회라서 결과를 1시간 동안 localStorage에 둔다.
(function () {
  var KEY = 'hub-status-v1';
  var TTL = 60 * 60 * 1000;      // 캐시 1시간
  var LATE_DAYS = 2;             // 매일 자동 갱신 사이트는 2일 넘게 배포가 없으면 지연
  var IDLE_DAYS = 30;            // 그 밖의 사이트는 30일 넘으면 '한동안 갱신 없음'

  var els = [].slice.call(document.querySelectorAll('.status[data-repo]'));
  var repos = els.map(function (e) { return e.dataset.repo; })
    .filter(function (r, i, a) { return a.indexOf(r) === i; });
  var ymd = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Seoul' });

  var cache = {};
  try { cache = JSON.parse(localStorage.getItem(KEY)) || {}; } catch (e) {}

  function ago(days, d) {
    if (days >= 1) return days + '일 전';
    var h = Math.floor((Date.now() - d.getTime()) / 36e5);
    return h < 1 ? '1시간 이내' : h + '시간 전';
  }

  function paint(map) {
    var autoTotal = 0, autoOk = 0, autoUnknown = 0;
    els.forEach(function (el) {
      var iso = map[el.dataset.repo];
      var auto = el.dataset.mode === 'auto';
      if (auto) autoTotal++;
      if (!iso) {
        if (auto) autoUnknown++;
        el.className = 'status'; el.textContent = '상태 확인 불가'; return;
      }
      var d = new Date(iso);
      var days = Math.floor((Date.now() - d.getTime()) / 864e5);
      var when = ago(days, d) + ' (' + ymd.format(d) + ')';
      if (auto && days <= LATE_DAYS) {
        autoOk++;
        el.className = 'status ok';
        el.textContent = '매일 자동 갱신, 마지막 배포 ' + when;
      } else if (auto) {
        el.className = 'status late';
        el.textContent = '갱신 지연, 마지막 배포 ' + when;
      } else {
        el.className = days > IDLE_DAYS ? 'status idle' : 'status recent';
        el.textContent = '마지막 배포 ' + when;
      }
      el.title = '마지막 GitHub Pages 배포 ' + d.toLocaleString('ko-KR', { timeZone: 'Asia/Seoul' });
    });
    var sum = document.getElementById('hub-summary');
    if (sum && autoTotal) {
      // 확인 불가는 지연으로 세지 않는다(API 한도 초과일 수 있음).
      var late = autoTotal - autoOk - autoUnknown;
      sum.textContent = '매일 자동 갱신 사이트 ' + autoTotal + '곳 중 ' + autoOk + '곳 정상' +
        (late ? ', ' + late + '곳 지연' : '') +
        (autoUnknown ? ', ' + autoUnknown + '곳 확인 불가(잠시 후 다시 열어 주세요)' : '');
      sum.className = 'summary ' + (late ? 'late' : autoUnknown ? '' : 'ok');
    }
  }

  if (cache.t && Date.now() - cache.t < TTL && cache.d) { paint(cache.d); return; }

  Promise.all(repos.map(function (r) {
    return fetch('https://api.github.com/repos/' + r + '/deployments?per_page=1')
      .then(function (res) { if (!res.ok) throw res.status; return res.json(); })
      .then(function (d) { return [r, d.length ? d[0].created_at : null]; })
      .catch(function () { return [r, null]; });
  })).then(function (pairs) {
    var map = {}, complete = true;
    pairs.forEach(function (p) {
      // 실패한 저장소는 지난 캐시 값으로 메운다(한도 초과 때 빈 칸 방지).
      map[p[0]] = p[1] || (cache.d && cache.d[p[0]]) || null;
      if (!p[1]) complete = false;
    });
    if (complete) {
      try { localStorage.setItem(KEY, JSON.stringify({ t: Date.now(), d: map })); } catch (e) {}
    }
    paint(map);
  });
})();
