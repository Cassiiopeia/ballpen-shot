(function () {
  var api = window.BallpenLang;

  // 저장소 접근이 막힌 브라우저에서는 선택을 기억하지 않고 동작
  function readStored() {
    try { return localStorage.getItem(api.STORAGE_KEY); } catch (e) { return null; }
  }
  function writeStored(lang) {
    try { localStorage.setItem(api.STORAGE_KEY, lang); } catch (e) { /* 저장 생략 */ }
  }

  function apply(lang) {
    var table = window.BallpenText[lang];
    document.documentElement.lang = lang;
    document.title = table.title;
    document.querySelectorAll('[data-i18n]').forEach(function (node) {
      node.textContent = table[node.getAttribute('data-i18n')];
    });
    document.querySelectorAll('[data-lang]').forEach(function (button) {
      button.setAttribute('aria-pressed', String(button.getAttribute('data-lang') === lang));
    });
  }

  document.querySelectorAll('[data-lang]').forEach(function (button) {
    button.addEventListener('click', function () {
      var lang = button.getAttribute('data-lang');
      writeStored(lang);
      var url = new URL(location.href);
      url.searchParams.set('lang', lang);
      history.replaceState(null, '', url);
      apply(lang);
    });
  });

  apply(api.resolve(location.search, readStored(), navigator.languages));
})();
