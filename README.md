# Bookfania

A Flutter reading companion with Google Books search, AI quizzes, private
libraries, friends, chat, quests, and weekly leagues.

## How it is built

The mobile app uses Firebase Authentication and the Firestore client SDK
directly. Book search calls Google Books, with Open Library as a backup.
Quizzes are made by one Cloud Function, `generateQuiz` in `quiz-function/`. It
checks the reader is signed in, limits quizzes per reader and per day, verifies
the book's title and author with its catalog, and asks OpenAI for the questions.
Book search and "Books you might like" use a second function, `searchBooks`,
which searches Google Books with the project's key, hides books Google marks as
mature, remembers each search for 24 hours, and allows 300 searches per reader
per day. If it is unavailable, the app searches Google Books and Open Library
directly. The OpenAI and Google Books keys stay in Firebase Secret Manager,
never in the app.

Firebase's display name is **bookfania**; its project ID is **readigo**
(project number **550818826311**).

## Run

Use Flutter 3.29.3 / Dart 3.7.2 or a compatible newer release. Enable your existing
Firebase Auth providers and Firestore, then deploy these client-access rules:

```sh
firebase deploy --only firestore --project readigo
flutter pub get
flutter run
```

If the database still contains prototype profiles without `accounts/{uid}`
mappings, follow [migration instructions](docs/RELEASE.md) first to retain their
friend codes, reviews, and progress. The app never claims private data by email.

### Quizzes (Cloud Function)

The function needs the Blaze plan and two secrets. Set them once; each command
asks you to paste the key, so it is not saved in your terminal history:

```sh
firebase functions:secrets:set OPENAI_API_KEY --project readigo
firebase functions:secrets:set GOOGLE_BOOKS_API_KEY --project readigo
```

Test and deploy:

```sh
cd quiz-function && npm install && npm test && cd ..
firebase deploy --only functions:quiz --project readigo
```

Limits are at the top of `quiz-function/index.js` (20 quizzes per reader per day,
1000 for the whole app, 300 searches per reader per day). Change them there and deploy again. To change a key, set
the secret again and redeploy. Server errors appear in the Firebase console under
Functions > Logs; kids only see friendly messages.

### Optional: direct OpenAI key for debug builds

For offline development you can skip the function. Create an ignored
`dev-secrets.json`:

```json
{"OPENAI_API_KEY": "YOUR_DEVELOPMENT_KEY", "DIRECT_OPENAI": true}
```

and run `flutter run --dart-define-from-file=dev-secrets.json` (or
`sh scripts/flutter_dev.sh run`). Without `"DIRECT_OPENAI": true` the app uses the
Cloud Function, even when the file is passed. Profile and release builds always
use the function. Hot reload does not add new Dart defines; stop and run again.
Never commit the file or share builds made with it: a key inside an app can be
extracted.

## Regression checks

```sh
flutter analyze --fatal-infos lib test
flutter test
flutter build apk --debug
cd functions
pnpm install --frozen-lockfile
pnpm test:rules
```

The Flutter tests use fake Firestore and mock HTTP responses. The rules suite
uses only a local demo Firestore emulator, with Node.js 22, pnpm 11 and Java 21.
These tests do not change production data or make paid OpenAI calls.

## Data and security model

- `accounts/{uid}` binds the authenticated UID to one immutable friend code.
- `users/{friendCode}` stores the reader's private account, lists, and progress.
- `publicProfiles/{friendCode}` exposes only selected profile and league fields.
- `libraries/{friendCode}/books/{id}` stores private reviews with stable IDs.
- `relationships/{sortedCodes}` stores two participants and their block status.
- `chat/{sortedCodes}/messages/{id}` stores immutable messages; membership,
  blocking and account deletion are checked on reads and writes.
- `quizAttempts/{id}` stores questions, local answer keys, and the owner's result.
  Completed attempts cannot be rewritten. Transaction retries return that result.
- `weeklyScores/{UTC-Monday}/players/{code}` stores self-reported weekly scores.
- `reports` and `reported_content` accept authenticated reports; other readers
  cannot view someone else's reports. Moderation requires an administrator.

Rules enforce ownership, field limits, atomic public/private profile updates,
and private-data boundaries. Quiz scoring, XP, quests and league placement are
client-calculated and **not tamper-proof**. They are suitable for personal reading
progress, not verified competitions. There are no server-enforced API quotas.

Weeks begin on Monday in UTC. Readers update their own league on opening the board
or submitting a quiz; there is no scheduled maintenance. Ranking queries paginate
in groups of 100 and display the top 100 plus the current reader. Their read cost
grows with the league's size. Attempts expire for submission after 24 hours but
are not automatically purged.

Account deletion is performed by the signed-in client and resumes after an
interruption. It deletes private profile/library/quiz data, authored reports and
known conversations, then deletes Firebase Auth. It retains a minimal private UID
mapping and public `{friendCode, deleted: true}` reservation to prevent code reuse.
Historical scores, reports written by others, and their private friend/block
references may remain; see [retention details](docs/RELEASE.md).

`functions/` retains earlier server code and admin migration tooling for reference,
plus the active Firestore rules tests. It is **not deployed or called by the app**.
Its former HTTP API tests are not part of the current model or CI.

The original classroom write-up and earlier audit are historical documents, not
the current architecture specification.
