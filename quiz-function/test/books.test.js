'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const {searchRequest, cacheKey, cleanItems, googleSearch} = require('../books');

const item = (id, extra = {}) => ({
  id,
  volumeInfo: {title: id, maturityRating: 'NOT_MATURE', imageLinks: {thumbnail: 'http://x'}, categories: ['Juvenile Fiction'],
    secret: 'drop me', ...extra},
  accessInfo: {webReaderLink: 'https://read', country: 'US'},
  saleInfo: {price: 1},
});

test('checks search requests', () => {
  assert.deepEqual(searchRequest({query: '  Harry   Potter '}), {mode: 'search', query: 'Harry Potter'});
  assert.deepEqual(searchRequest({mode: 'suggest', query: 'inauthor:"Roald Dahl"'}),
    {mode: 'suggest', query: 'inauthor:"Roald Dahl"'});
  for (const bad of [{query: ''}, {query: 'x'.repeat(201)}, {query: 5}, {mode: 'other', query: 'a'},
    {mode: 'suggest', query: 'anything'}, null]) {
    assert.throws(() => searchRequest(bad), {code: 'invalid-argument'});
  }
  assert.equal(cacheKey(searchRequest({query: 'MATILDA'})), cacheKey(searchRequest({query: 'matilda'})));
});

test('hides mature books and keeps only what the app shows', () => {
  const items = cleanItems([item('a'), item('b', {maturityRating: 'MATURE'}), {nope: 1}], 'search');
  assert.deepEqual(items.map(i => i.id), ['a']);
  assert.equal(items[0].volumeInfo.secret, undefined);
  assert.deepEqual(items[0].accessInfo, {webReaderLink: 'https://read'});
  assert.equal(items[0].saleInfo, undefined);
  assert.deepEqual(cleanItems([item('c', {imageLinks: undefined})], 'suggest'), []);
  // Suggestions skip the author's books for adults; search still shows them.
  const adult = item('letters', {categories: ['Biography & Autobiography']});
  assert.deepEqual(cleanItems([adult, item('teen', {categories: ['Young Adult Fiction']})], 'suggest').map(i => i.id),
    ['teen']);
  assert.equal(cleanItems([adult], 'search').length, 1);
  assert.deepEqual(cleanItems(undefined, 'search'), []);
});

test('sends the key, and errors when Google is busy', async () => {
  let url;
  const items = await googleSearch({mode: 'suggest', query: 'inauthor:"X"'}, {
    key: 'k',
    fetchFn: async u => { url = u; return {ok: true, json: async () => ({items: [item('a')]})}; },
  });
  assert.equal(items.length, 1);
  assert.equal(url.searchParams.get('key'), 'k');
  assert.equal(url.searchParams.get('langRestrict'), 'en');
  await assert.rejects(
    googleSearch({mode: 'search', query: 'x'}, {key: 'k', fetchFn: async () => ({ok: false, status: 429})}),
    {code: 'unavailable'});
});
