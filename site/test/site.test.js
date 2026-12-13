const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const { resolve, normalize } = require('../lang.js');
const text = require('../text.js');

// [이름, 주소 query, 저장값, 브라우저 언어, 기대값]
const cases = [
  ['query ko beats stored and browser', '?lang=ko', 'en', ['en-US'], 'ko'],
  ['query en beats stored and browser', '?lang=en', 'ko', ['ko-KR'], 'en'],
  ['query is case and region insensitive', '?lang=KO-kr', null, [], 'ko'],
  ['unknown query falls back to stored', '?lang=fr', 'ko', ['en'], 'ko'],
  ['empty query falls back to stored', '?lang=', 'ko', ['en'], 'ko'],
  ['stored beats browser', '', 'en', ['ko-KR'], 'en'],
  ['unknown stored falls back to browser', '', 'xx', ['ko-KR'], 'ko'],
  ['first supported browser language wins', '', null, ['fr-FR', 'ko', 'en'], 'ko'],
  ['unsupported browser languages give en', '', null, ['ja', 'fr'], 'en'],
  ['nothing given gives en', '', null, undefined, 'en'],
];

for (const [name, search, stored, browser, expected] of cases) {
  test(name, () => assert.strictEqual(resolve(search, stored, browser), expected));
}

test('normalize rejects empty values', () => {
  assert.strictEqual(normalize(null), null);
  assert.strictEqual(normalize(''), null);
});

test('both languages have the same keys', () => {
  assert.deepStrictEqual(Object.keys(text.ko).sort(), Object.keys(text.en).sort());
});

test('every data-i18n key exists', () => {
  const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
  const keys = [...html.matchAll(/data-i18n="([^"]+)"/g)].map((m) => m[1]);
  assert.ok(keys.length > 0);
  for (const key of keys) assert.ok(key in text.en, key);
});
