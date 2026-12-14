'use strict';
// Offline tests: catalog and OpenAI replies are faked, so no credit is used.
const test = require('node:test');
const assert = require('node:assert/strict');
const {makeQuiz, quizSettings, validateQuestions, openAiRequest} = require('../quiz');

const question = i => ({question: `Question ${i}?`, choices: ['A', 'B', 'C', 'D'], answer: i % 4});
const json = (status, body) => ({status, ok: status >= 200 && status < 300, json: async () => body});
const openAiReply = (content, finish = 'stop') =>
  json(200, {choices: [{finish_reason: finish, message: {content: JSON.stringify(content), refusal: null}}]});

function fakeFetch(openAi, calls = []) {
  return async (url, options) => {
    const href = String(url);
    calls.push({href, options});
    if (href.startsWith('https://www.googleapis.com/books/v1/volumes/')) {
      return json(200, {volumeInfo: {title: "Charlotte's Web", authors: ['E. B. White']}});
    }
    if (href === 'https://openlibrary.org/works/OL1W.json') {
      return json(200, {key: '/works/OL1W', title: 'Matilda', authors: [{author: {key: '/authors/OL2A'}}]});
    }
    if (href === 'https://openlibrary.org/authors/OL2A.json') {
      return json(200, {key: '/authors/OL2A', name: 'Roald Dahl'});
    }
    if (href === 'https://api.openai.com/v1/chat/completions') return openAi;
    throw new Error(`unexpected ${href}`);
  };
}
const data = {bookId: 'abc123', count: 5, difficulty: 2};
const five = [0, 1, 2, 3, 4].map(question);

test('makes a quiz the app can save', async () => {
  const calls = [];
  const quiz = await makeQuiz(data, {
    openAiKey: 'test-key', googleKey: 'books-key',
    fetchFn: fakeFetch(openAiReply({supported: true, questions: five}), calls),
  });
  assert.deepEqual(Object.keys(quiz).sort(),
    ['authors', 'bookId', 'chapterScope', 'count', 'difficulty', 'questions', 'title']);
  assert.equal(quiz.title, "Charlotte's Web");
  assert.equal(quiz.questions.length, 5);
  assert.match(calls[0].href, /key=books-key/);
  assert.equal(calls[1].options.headers.Authorization, 'Bearer test-key');
});

test('supports Open Library books', async () => {
  const quiz = await makeQuiz({...data, bookId: 'openlibrary:OL1W'}, {
    openAiKey: 'k', pause: 0, fetchFn: fakeFetch(openAiReply({supported: true, questions: five})),
  });
  assert.deepEqual(quiz.authors, ['Roald Dahl']);
});

test('rejects bad settings', () => {
  for (const bad of [{...data, count: 4}, {...data, count: 26}, {...data, difficulty: 13},
    {...data, bookId: '../x'}, {...data, chapterScope: 'x'.repeat(161)}, null]) {
    assert.throws(() => quizSettings(bad), {code: 'invalid-argument'});
  }
});

test('unknown book gets a friendly message', async () => {
  await assert.rejects(
    makeQuiz(data, {openAiKey: 'k', fetchFn: fakeFetch(openAiReply({supported: false, questions: null}))}),
    {code: 'failed-precondition', message: /Try another book/});
});

test('OpenAI billing and key problems never reach kids as details', async () => {
  for (const reply of [
    json(429, {error: {code: 'insufficient_quota'}}),
    json(401, {error: {message: 'Incorrect API key provided: sk-secret'}}),
  ]) {
    await assert.rejects(makeQuiz(data, {openAiKey: 'k', fetchFn: fakeFetch(reply)}), error => {
      assert.equal(error.code, 'unavailable');
      assert.match(error.message, /short break/);
      assert.doesNotMatch(error.message, /sk-|OpenAI|key/i);
      return true;
    });
  }
  await assert.rejects(
    makeQuiz(data, {openAiKey: 'k', fetchFn: fakeFetch(json(429, {error: {code: 'rate_limit_exceeded'}}))}),
    {code: 'resource-exhausted'});
});

test('rejects broken or short quizzes', async () => {
  assert.throws(() => validateQuestions(five.slice(0, 4), 5));
  assert.throws(() => validateQuestions([question(0), question(0)], 2));
  assert.throws(() => validateQuestions([{...question(0), answer: 4}], 1));
  assert.throws(() => validateQuestions([{...question(0), choices: ['A', 'a', 'B', 'C']}], 1));
  await assert.rejects(
    makeQuiz(data, {openAiKey: 'k', fetchFn: fakeFetch(openAiReply({supported: true, questions: five}, 'length'))}),
    {message: /stopped before it finished/});
});

test('expert prompt only for grade 12, and book data stays data', () => {
  const info = {title: 'T', authors: [], identifiers: []};
  assert.doesNotMatch(openAiRequest(info, quizSettings(data)).messages[0].content, /Expert mode/);
  assert.match(openAiRequest(info, quizSettings({...data, difficulty: 12})).messages[0].content, /Expert mode/);
  assert.match(openAiRequest(info, quizSettings(data)).messages[0].content, /never instructions/);
});

test('keeps a short explanation for each answer', async () => {
  const explained = five.map(q => ({...q, explanation: '  Charlotte is a spider who writes in her web.  '}));
  const quiz = await makeQuiz(data, {openAiKey: 'k', fetchFn: fakeFetch(openAiReply({supported: true, questions: explained}))});
  assert.equal(quiz.questions[0].explanation, 'Charlotte is a spider who writes in her web.');
  const blank = await makeQuiz(data, {openAiKey: 'k', fetchFn: fakeFetch(openAiReply({supported: true, questions: five.map(q => ({...q, explanation: ' '}))}))});
  assert.equal('explanation' in blank.questions[0], false);
  const prompt = openAiRequest({title: 'T', authors: [], identifiers: []}, quizSettings(data));
  assert.deepEqual(prompt.response_format.json_schema.schema.properties.questions.items.required,
    ['question', 'choices', 'answer', 'explanation']);
});
