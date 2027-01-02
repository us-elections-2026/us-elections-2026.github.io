// hub.html 상태 줄 (2026-12-26 모든 카드를 자료 기준일로).
//  - data-status-url이 있는 카드: 그 사이트의 status.json에서 자료 기준일(data_as_of)을 읽는다.
//    오늘(KST)과의 차이가 late_after_days를 넘으면 '자료 지연'. late_after_days가 없으면(손 갱신) 지연을 따지지 않는다.
//    data-ended가 있으면 수집을 끝낸 사이트라 '수집 종료'로 표시한다.
//  - data-as-of만 있는 카드: 아직 status.json을 내지 않는 사이트. hub.html에 적은 기준일을 쓴다.
//  - data-complete(또는 status.json의 complete): 끝난 사례. '완결된 사례'로 적고 날수를 따지지 않는다.
//  - 기준일을 알 수 없으면 GitHub 마지막 배포 시각을 '배포일'이라고 밝혀 적는다. 비인증 API는 IP당 시간당 60회라 1시간 캐시.
//  - data-bill이 있는 문구: 조기경보가 매일 내는 법안 상태 정본(bill_status.json)에서 읽는다. 못 읽으면 적혀 있던 문구를 둔다.
(function () {
  var KEY = 'hub-status-v2';
  var TTL = 60 * 60 * 1000;
  var IDLE_DAYS = 30;
  var BILLS = 'https://us-congress-watch.github.io/early-warning/bill_status.json';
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
    el.textContent = prefix + '배포일 ' + when + ' (' + agoDays(n) + ')';
    el.title = '마지막 GitHub Pages 배포 ' + d.toLocaleString('ko-KR', { timeZone: 'Asia/Seoul' });
  }

  // 손으로 갱신하는 사이트와 끝난 사례의 기준일
  function showAsOf(el, asOf, basis, complete) {
    var n = daysSince(asOf);
    el.className = 'status' + (complete ? '' : n > IDLE_DAYS ? ' idle' : ' recent');
    el.textContent = complete ? '완결된 사례, 자료 기준일 ' + asOf : '자료 기준일 ' + asOf + ' (' + agoDays(n) + ')';
    el.title = basis || '';
    return { auto: false };
  }

  var results = els.map(function (el) {
    var repo = el.dataset.repo, url = el.dataset.statusUrl;
    if (!url && el.dataset.asOf) return showAsOf(el, el.dataset.asOf, el.dataset.basis, 'complete' in el.dataset);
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
      if (s.complete || s.late_after_days == null) return showAsOf(el, s.data_as_of, s.basis, s.complete);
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

  // 법안 상태 문구. "12월 21일" 꼴의 날짜는 미국 날짜, 확인일은 한국 날짜
  function md(s) { var p = s.split('-'); return (p[0] === today.slice(0, 4) ? '' : p[0] + '년 ') + (+p[1]) + '월 ' + (+p[2]) + '일'; }
  var billEls = [].slice.call(document.querySelectorAll('[data-bill]'));
  if (billEls.length) getJSON(BILLS).then(function (d) {
    billEls.forEach(function (el) {
      var b = d.bills[el.dataset.bill];
      if (!b) return;
      var over = b.code === 'presented' && b.decide_by && Date.parse(b.checked) - Date.parse(b.decide_by) >= 2 * 864e5;   // 한국 아침은 미국 전날이라 하루 더 기다린다
      el.textContent = el.dataset.lead + b.sentence_ko + '(' + (b.law ? 'P.L. ' + b.law + ', ' : '') + '미국 ' + md(b.date) +
        (over ? ', 대통령 결정 시한 ' + md(b.decide_by) + '이 지났으나 결과 기록은 아직 없음' : '') +
        ', ' + md(b.checked) + ' 확인' + (b.check === 'ok' ? '' : ', 그 뒤 확인 실패') + ')' + el.dataset.tail;
    });
  }).catch(function () {});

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
      sum.textContent = '자료 기준일을 스스로 내는 사이트 ' + auto.length + '곳 중 ' + ok + '곳 자료 최신' +
        (late ? ', ' + late + '곳 자료 지연' : '') +
        (ended ? ', ' + ended + '곳 수집 종료' : '') +
        (unknown ? ', ' + unknown + '곳 기준일 확인 불가' : '');
      sum.className = 'summary ' + (late ? 'late' : unknown ? '' : 'ok');
    }
  });
})();
