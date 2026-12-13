// 언어 결정 순서: 주소 ?lang= > 저장한 선택 > 브라우저 언어 > en
(function (root) {
  var LANGS = ['en', 'ko'];
  var STORAGE_KEY = 'ballpen-lang';

  function normalize(value) {
    if (!value) return null;
    var code = String(value).toLowerCase().split('-')[0];
    return LANGS.indexOf(code) === -1 ? null : code;
  }

  function resolve(search, stored, browserLanguages) {
    var query = normalize(new URLSearchParams(search || '').get('lang'));
    if (query) return query;
    var saved = normalize(stored);
    if (saved) return saved;
    var list = browserLanguages || [];
    for (var i = 0; i < list.length; i++) {
      var match = normalize(list[i]);
      if (match) return match;
    }
    return 'en';
  }

  var api = { LANGS: LANGS, STORAGE_KEY: STORAGE_KEY, normalize: normalize, resolve: resolve };
  if (typeof module !== 'undefined') module.exports = api;
  else root.BallpenLang = api;
})(this);
