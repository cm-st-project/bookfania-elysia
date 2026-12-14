'use strict';
// The app's Cloud Functions: generateQuiz makes a quiz with OpenAI, and
// searchBooks searches Google Books. Both keep their keys on the server
// instead of inside the app.
const {initializeApp} = require('firebase-admin/app');
const {getFirestore, FieldValue, Timestamp} = require('firebase-admin/firestore');
const {onCall, HttpsError} = require('firebase-functions/v2/https');
const {defineSecret} = require('firebase-functions/params');
const logger = require('firebase-functions/logger');
const {createHash} = require('node:crypto');
const {QuizError, makeQuiz} = require('./quiz');
const {searchRequest, cacheKey, googleSearch} = require('./books');

initializeApp();
const db = getFirestore();
const openAiKey = defineSecret('OPENAI_API_KEY');
const googleBooksKey = defineSecret('GOOGLE_BOOKS_API_KEY');

// Limits that keep the OpenAI bill small. Change them here and redeploy.
const PER_KID_PER_DAY = 20;
const WHOLE_APP_PER_DAY = 1000;
// Book searches per kid per day, to protect the Google Books daily limit.
const SEARCHES_PER_KID_PER_DAY = 300;
// Popular searches are remembered so they don't use the Google limit again.
const SEARCH_CACHE_HOURS = 24;

const dayKey = () => new Date().toISOString().slice(0, 10); // UTC

/** Counts this quiz for the day, or refuses when a limit is reached. */
async function useQuota(uid, day) {
  const accountRef = db.doc(`accounts/${uid}`);
  // Same document path the app deletes when an account is deleted.
  const kidRef = db.doc(`accounts/${uid}/usage/${day}_quiz`);
  const appRef = db.doc(`quizUsage/${day}`);
  await db.runTransaction(async tx => {
    const [account, kid, app] = await Promise.all([tx.get(accountRef), tx.get(kidRef), tx.get(appRef)]);
    const code = account.get('friendCode');
    if (!account.exists || account.get('deleting') || typeof code !== 'string') {
      throw new QuizError('failed-precondition', 'Finish setting up your account first.');
    }
    const user = await tx.get(db.doc(`users/${code}`));
    if (!user.exists || user.get('deleting') || user.get('ownerUid') !== uid) {
      throw new QuizError('failed-precondition', 'Account unavailable. Please sign in again.');
    }
    if ((kid.get('count') || 0) >= PER_KID_PER_DAY) {
      throw new QuizError('resource-exhausted', `You made ${PER_KID_PER_DAY} quizzes today. Come back tomorrow for more!`);
    }
    if ((app.get('count') || 0) >= WHOLE_APP_PER_DAY) {
      throw new QuizError('resource-exhausted', 'Quizzes are taking a short break. Please try again tomorrow.', 'whole-app daily limit');
    }
    const expiresAt = Timestamp.fromMillis(Date.now() + 7 * 86400000);
    tx.set(kidRef, {count: FieldValue.increment(1), expiresAt}, {merge: true});
    tx.set(appRef, {count: FieldValue.increment(1), expiresAt}, {merge: true});
  });
  return [kidRef, appRef];
}

exports.generateQuiz = onCall(
  {
    region: 'us-central1',
    secrets: [openAiKey, googleBooksKey],
    timeoutSeconds: 150,
    memory: '256MiB',
    maxInstances: 10,
  },
  async request => {
    const uid = request.auth?.uid;
    if (!uid) throw new HttpsError('unauthenticated', 'Please sign in to take a quiz.');
    let counted = [];
    try {
      counted = await useQuota(uid, dayKey());
      return await makeQuiz(request.data, {openAiKey: openAiKey.value(), googleKey: googleBooksKey.value()});
    } catch (error) {
      // Give back the quiz if it failed after it was counted.
      await Promise.all(counted.map(ref => ref.set({count: FieldValue.increment(-1)}, {merge: true})))
        .catch(() => {});
      if (error instanceof QuizError) {
        if (error.detail) logger.warn('Quiz failed', {reason: error.detail});
        throw new HttpsError(error.code, error.message);
      }
      logger.error('Quiz failed', error);
      throw new HttpsError('internal', 'The quiz could not be made. Please retry.');
    }
  },
);

// Recent searches on this server instance, to skip Firestore reads too.
const memoryCache = new Map();

async function countSearch(uid) {
  const ref = db.doc(`accounts/${uid}/usage/${dayKey()}_search`);
  await db.runTransaction(async tx => {
    const usage = await tx.get(ref);
    if ((usage.get('count') || 0) >= SEARCHES_PER_KID_PER_DAY) {
      throw new QuizError('resource-exhausted', 'You searched a lot today! Try again tomorrow.');
    }
    tx.set(ref, {count: FieldValue.increment(1), expiresAt: Timestamp.fromMillis(Date.now() + 7 * 86400000)}, {merge: true});
  });
}

exports.searchBooks = onCall(
  {
    region: 'us-central1',
    secrets: [googleBooksKey],
    timeoutSeconds: 30,
    memory: '256MiB',
    maxInstances: 10,
  },
  async request => {
    const uid = request.auth?.uid;
    if (!uid) throw new HttpsError('unauthenticated', 'Please sign in to search.');
    try {
      const search = searchRequest(request.data);
      await countSearch(uid);
      const key = cacheKey(search);
      const now = Date.now();
      const remembered = memoryCache.get(key);
      if (remembered && remembered.expires > now) return {items: remembered.items};

      const id = createHash('sha256').update(key).digest('hex').slice(0, 40);
      const ref = db.doc(`bookSearchCache/${id}`);
      const stored = await ref.get();
      let items;
      if (stored.exists && stored.get('key') === key && stored.get('expiresAt')?.toMillis() > now) {
        items = JSON.parse(stored.get('items'));
      } else {
        items = await googleSearch(search, {key: googleBooksKey.value()});
        const expiresAt = Timestamp.fromMillis(now + SEARCH_CACHE_HOURS * 3600000);
        // Stored as text: Firestore can't save some of Google's nested lists.
        await ref.set({key, items: JSON.stringify(items), expiresAt}).catch(() => {});
      }
      if (memoryCache.size >= 300) memoryCache.delete(memoryCache.keys().next().value);
      memoryCache.set(key, {items, expires: now + 3600000});
      return {items};
    } catch (error) {
      if (error instanceof QuizError) {
        if (error.detail) logger.warn('Search failed', {reason: error.detail});
        throw new HttpsError(error.code, error.message);
      }
      logger.error('Search failed', error);
      throw new HttpsError('internal', 'Book search is busy. Please try again.');
    }
  },
);
