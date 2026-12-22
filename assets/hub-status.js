// hub.html 상태 줄 (2026-12-01 자료 기준일 방식).
//  - data-status-url이 있는 카드(갱신 주기는 사이트마다 다름): 그 사이트의 status.json에서 자료 기준일(data_as_of)을 읽는다.
//    오늘(KST)과의 차이가 late_after_days를 넘으면 '자료 지연'. status.json을 못 읽으면 배포 시각으로 대신한다.
//    data-ended가 있으면 수집을 끝낸 사이트라 지연을 따지지 않고 '수집 종료'로 표시한다.
//  - 나머지 카드: GitHub deployments API의 마지막 배포 시각. 비인증 API는 IP당 시간당 60회라 1시간 캐시.
(function () {
  var KEY = 'hub-status-v2';
  var TTL = 60 * 60 * 1000;
  var IDLE_DAYS = 30;
  var ymd = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Seoul' });
  var today = ymd.format(new Date());

  var els = [].slice.call(document.querySelectorAll('.status[data-repo]'));
  var cache = {};
  try { cache = JSON.parse(localStorage.getItem(KEY)) || {}; } catch (e) {}

  function daysSince(dateStr) { return Math.round((Date.parse(today) - Date.parse(dateStr)) / 864e5); }
  function agoDays(n) { return n <= 0 ? '오늘' : n + '일 전'; }

  function getJSON(url) {
    return fetch(url, { cache: 'no-cache' })
      .then(function (r) { if (!r.ok) throw r.status; return r.json(); });
  }

  // 마지막 배포 시각: 저장소별로 한 번만 묻고 1시간 캐시한다.
  var deployCache = (cache.t && Date.now() - cache.t < TTL && cache.d) || null;
  var deployPending = {};
  function lastDeploy(repo) {
    if (deployCache && deployCache[repo]) return Promise.resolve(deployCache[repo]);
    if (!deployPending[repo]) {
      deployPending[repo] = getJSON('https://api.github.com/repos/' + repo + '/deployments?per_page=1')
        .then(function (d) { return d.length ? d[0].created_at : null; })
        .catch(function () { return (cache.d && cache.d[repo]) || null; });
    }
    return deployPending[repo];
  }

  function showDeploy(el, iso, prefix) {
    if (!iso) { el.className = 'status'; el.textContent = prefix + '상태 확인 불가'; return; }
    var d = new Date(iso), when = ymd.format(d), n = daysSince(when);
    el.className = 'status ' + (n > IDLE_DAYS ? 'idle' : 'recent');
    el.textContent = prefix + '마지막 배포 ' + agoDays(n) + ' (' + when + ')';
    el.title = '마지막 GitHub Pages 배포 ' + d.toLocaleString('ko-KR', { timeZone: 'Asia/Seoul' });
  }

  var results = els.map(function (el) {
    var repo = el.dataset.repo, url = el.dataset.statusUrl;
    if (!url) {
      return lastDeploy(repo).then(function (iso) { showDeploy(el, iso, ''); return { auto: false, iso: iso, repo: repo }; });
    }
    return getJSON(url).then(function (s) {
      if (!s.data_as_of) throw 'no date';
      if ('ended' in el.dataset) {
        el.className = 'status';
        el.textContent = '수집 종료, 자료 기준일 ' + s.data_as_of;
        el.title = s.basis;
        return { auto: true, state: 'ended' };
      }
      var n = daysSince(s.data_as_of), late = n > s.late_after_days;
      el.className = 'status ' + (late ? 'late' : 'ok');
      el.textContent = (late ? '자료 지연, 기준일 ' : '자료 기준일 ') + s.data_as_of + ' (' + agoDays(n) + ')';
      el.title = s.basis + ', ' + s.late_after_days + '일 넘으면 지연으로 표시';
      return { auto: true, state: late ? 'late' : 'ok' };
    }).catch(function () {
      return lastDeploy(repo).then(function (iso) {
        showDeploy(el, iso, '자료 기준일 확인 불가, ');
        return { auto: true, state: 'unknown', iso: iso, repo: repo };
      });
    });
  });

  Promise.all(results).then(function (rs) {
    // 배포 시각 캐시 저장(전부 성공했을 때만)
    var map = {}, complete = true;
    rs.forEach(function (r) { if (r.repo) { map[r.repo] = r.iso; if (!r.iso) complete = false; } });
    if (complete && !deployCache && Object.keys(map).length) {
      try { localStorage.setItem(KEY, JSON.stringify({ t: Date.now(), d: map })); } catch (e) {}
    }
    var auto = rs.filter(function (r) { return r.auto; });
    var ok = auto.filter(function (r) { return r.state === 'ok'; }).length;
    var late = auto.filter(function (r) { return r.state === 'late'; }).length;
    var ended = auto.filter(function (r) { return r.state === 'ended'; }).length;
    var unknown = auto.length - ok - late - ended;
    var sum = document.getElementById('hub-summary');
    if (sum && auto.length) {
      sum.textContent = '자료 기준일을 내는 사이트 ' + auto.length + '곳 중 ' + ok + '곳 자료 최신' +
        (late ? ', ' + late + '곳 자료 지연' : '') +
        (ended ? ', ' + ended + '곳 수집 종료' : '') +
        (unknown ? ', ' + unknown + '곳 기준일 확인 불가' : '');
      sum.className = 'summary ' + (late ? 'late' : unknown ? '' : 'ok');
    }
  });
})();
