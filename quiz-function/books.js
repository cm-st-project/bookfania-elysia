'use strict';
// Book search through Google Books with the project's key, so the app does
// not share Google's small keyless daily limit. No Firebase dependencies.

const {QuizError} = require('./quiz');

const fail = (code, message, detail) => {
  throw new QuizError(code, message, detail);
};

/** Checks the request from the app. Suggestions use only author or genre searches. */
function searchRequest(data) {
  const mode = data?.mode ?? 'search';
  const raw = data?.query;
  if (mode !== 'search' && mode !== 'suggest') fail('invalid-argument', 'Unknown search type.');
  if (typeof raw !== 'string') fail('invalid-argument', 'Type a title or author.');
  const query = raw.trim().replace(/\s+/g, ' ');
  if (!query || query.length > 200) fail('invalid-argument', 'Please use a shorter search.');
  if (mode === 'suggest' && !/^(inauthor|subject):"[^"]{1,150}"$/.test(query)) {
    fail('invalid-argument', 'Unknown suggestion.');
  }
  return {mode, query};
}

/** The same search typed in different ways shares one cache entry. Bump the
 * version when the filtering changes, so old cached results aren't used. */
const cacheKey = ({mode, query}) => `v2:${mode}:${query.toLowerCase()}`;

/** Books Google files for children or teens, for example "Juvenile Fiction". */
const forYoungReaders = info =>
  Array.isArray(info.categories) &&
  info.categories.some(c => typeof c === 'string' && /juvenile|young adult/i.test(c));

function pick(object, keys) {
  if (!object || typeof object !== 'object') return undefined;
  const out = {};
  for (const key of keys) if (object[key] !== undefined) out[key] = object[key];
  return out;
}

/**
 * Keeps only what the app shows, and only books Google marks as not for
 * mature readers. Suggestions also need English and a cover.
 */
function cleanItems(items, mode) {
  if (!Array.isArray(items)) return [];
  return items
    .filter(item => typeof item?.id === 'string' && item.volumeInfo?.maturityRating === 'NOT_MATURE')
    // Suggestions also need a cover and must be filed as a children's or
    // teen book: authors like E. B. White also wrote books for adults.
    .filter(item => mode !== 'suggest' ||
      ((item.volumeInfo.imageLinks?.thumbnail || item.volumeInfo.imageLinks?.smallThumbnail) &&
        forYoungReaders(item.volumeInfo)))
    .map(item => ({
      id: item.id,
      volumeInfo: pick(item.volumeInfo, [
        'title', 'authors', 'pageCount', 'description', 'categories', 'imageLinks',
        'previewLink', 'infoLink', 'canonicalVolumeLink', 'maturityRating',
      ]),
      ...(item.accessInfo?.webReaderLink && {accessInfo: {webReaderLink: item.accessInfo.webReaderLink}}),
    }));
}

async function googleSearch({mode, query}, {key, fetchFn = fetch}) {
  const url = new URL('https://www.googleapis.com/books/v1/volumes');
  url.searchParams.set('q', query);
  url.searchParams.set('maxResults', '20');
  url.searchParams.set('printType', 'books');
  if (mode === 'suggest') url.searchParams.set('langRestrict', 'en');
  if (key) url.searchParams.set('key', key);
  let response;
  try {
    response = await fetchFn(url, {signal: AbortSignal.timeout(15000)});
  } catch (error) {
    fail('unavailable', 'Book search is busy. Please try again.', String(error));
  }
  if (!response.ok) {
    fail('unavailable', 'Book search is busy. Please try again.', `google books ${response.status}`);
  }
  let data;
  try {
    data = await response.json();
  } catch {
    fail('unavailable', 'Book search is busy. Please try again.', 'google books bad JSON');
  }
  return cleanItems(data?.items, mode);
}

module.exports = {searchRequest, cacheKey, cleanItems, googleSearch};
