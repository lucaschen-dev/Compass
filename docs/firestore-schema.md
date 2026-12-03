# Firestore schema

Compass uses Firebase project `compass-database-480ea`. Firebase Auth owns email and password. Firestore does not store password hashes, and personal calendar URLs or imports never leave the device.

Guide text, course catalogs, graduation requirements, club and event definitions, and sample classmates ship in the app. Firestore stores the school catalog stubs, private user profiles and state, opt-in directory entries, friend requests, friend messages, shared posts and replies, and each account’s older demo chat backup.

## Collections

```text
schools/{schoolId}
users/{uid}
users/{uid}/schools/{schoolId}
schools/{schoolId}/directory/{uid}
schools/{schoolId}/friendRequests/{pairId}
schools/{schoolId}/friendRequests/{pairId}/messages/{messageId}
schools/{schoolId}/posts/{postId}
schools/{schoolId}/posts/{postId}/replies/{replyId}
users/{uid}/schools/{schoolId}/threads/{threadId}
users/{uid}/schools/{schoolId}/threads/{threadId}/messages/{messageId}
```

`schoolId` is `alderline` or `cedarbrook`. The private blob is the document `users/{uid}/schools/{schoolId}` (a Firestore path has to contain an even number of segments).

## Documents

**School catalog** (`schools/alderline`, `schools/cedarbrook`): `id`, `name`, `location`, `initials`, `emailDomain`.

**Profile** (`users/{uid}`): `email`, `name`, `grade`, `schoolId`, `updatedAt`. New accounts must verify an email at the exact approved school domain, using a Compass password or the Google option on the web. Retired demo school profiles remain available to their existing members. The account’s school is fixed after profile creation.

**Private state** (`users/{uid}/schools/{schoolId}`), one read and one write per sync:

| Field | Type |
|---|---|
| `prefs` | map `{ interests: string[], meetupTime: string }` |
| `friends` | string[] of legacy demo contact IDs |
| `clubApplies` | string[] |
| `requirementProgress` | map of requirement id to completed count |
| `guideProgress` | string[] |
| `savedPosts` | string[] |
| `likedPosts` | string[] |
| `followedTags` | string[] |
| `updatedAt` | timestamp |

**Directory** (`schools/{schoolId}/directory/{uid}`): `name` only. An account can show or hide its own name. Existing users can receive a request without listing their name by sharing their exact Compass code, which is their Firebase Auth UID. Directory entries are opt-in and private profile fields are not copied into them. When the private name changes, an account can hide and publish its name again. Directory visibility stays within that Compass school.

**Friend request** (`schools/{schoolId}/friendRequests/{pairId}`): sorted `participants` (exactly two Firebase UIDs), `senderId`, `recipientId`, `senderName`, `status`, `createdAt`, `updatedAt`. The document ID is the two sorted UIDs joined with `:`. Status begins at `pending`. The recipient can change it to `accepted` or `declined`, and the sender can change it to `canceled`. On acceptance the recipient adds `recipientName` from their own profile. Only accepted requests count as friends, and both people can see the accepted relationship. One canonical document and transactional writes keep simultaneous sends and retries consistent. A canceled request can be sent again. Decline is terminal.

**Friend message** (`schools/{schoolId}/friendRequests/{pairId}/messages/{messageId}`): `senderId`, `text` (up to 4,000 characters), and `createdAt` (server timestamp). A message can include a same-conversation `replyTo` reference or a resized `photo` of up to 256 KiB. Only participants in an accepted friendship at the same school can read messages. Each participant manages their own entry in `reactions`. The sender can append up to five edits to `editHistory` within 15 minutes or replace the message with an `unsentAt` marker within two minutes. Undoing a send clears the text, photo, edit history and reactions. The ID starts with the sender's UID so retrying with the same ID delivers one message. The conversation listens to up to 50 recent messages and uses timestamp and ID cursors for earlier pages. Firebase stores the messages without end-to-end encryption.

**Post:** `id`, `authorId` (the Auth uid), `title`, `body`, `category`, `subtag`, `at`, `anonymous`, `priority`, `askedPerson`, `photos`, `likes`. Replies are separate documents. Photo Gallery posts can embed up to four compressed base64 photos (160,000 characters each). Compass rebuilds shared photos from pixels, omitting original metadata. Photos attached to non-gallery posts and demo chats stay on the device.

**Reply:** `id`, `author`, `authorId`, `body`, `at`.

**Legacy demo thread:** `id`, `title`, `participantIds`, `group`, `unread`, `pinned`, `muted`, `archived`, `left`, `updatedAt`. Drafts stay on the device. Demo contact IDs are display metadata. The UID in the path owns the backup and is the only account allowed to read it.

**Legacy demo message:** `id`, `senderId`, `text`, `createdAt`, `replyTo`, `reaction`, `unsent`, `edited`. Delete-for-me hides the message on the current device.

## Sync

The app hydrates private state once at sign-in into SharedPreferences and the in-memory controllers. Later edits write through after a short debounce. Home reloads when its local cache is older than five minutes. An open friend conversation listens for new messages until the screen closes. Sending requires a Firestore acknowledgement, and the composer retains failed drafts for retry.

## Rules

Profile and private state are limited to `request.auth.uid`. Directory reads require matching school membership. A directory owner can publish only their current profile name. Friend request queries must filter by the signed-in UID in `participants`. Rules verify the request participants, their school, the sender name, and who can accept, decline, or cancel. Friend message reads and sends require an accepted friendship and matching school membership for both accounts. Message queries must specify a limit of 50 or less. Posts and replies require the user’s school to match. Authors may edit their own posts and replies. A post owner can remove replies when deleting their post. Legacy demo backup access requires the matching school and account UID in its path. The former shared demo chat path is denied because demo IDs do not establish historical participants. Calendar and password fields are rejected. Rules are in `firestore.rules`.


Shared posts and replies can include an `authorName` snapshot. Firestore verifies that it matches the signed-in author's private profile name. An anonymous post must omit `authorName`. Named legacy posts and replies can still omit the field until their author republishes the attribution through the app. School members can read the name alongside the shared content without getting access to the author's private profile or changing directory visibility.

## School applications and discovery

`schoolApplications/{uid}` stores the applicant's verified account email, school contact and registration details, WebCal confirmation, a resized logo, catalogue metadata, review status, and timestamps. The attached PDF lives in numbered documents under `catalogueChunks`. The private `upload/catalogue` document records progress for the current upload. Each batch validates the numbered chunks it adds. Once the upload is complete, the applicant creates the pending application and reviewers can read it. Earlier applications with single-batch uploads remain readable.

`platformAdmins/{uid}` stores a verified account's exact normalized email. Client writes to this collection are denied. An administrator with trusted Admin SDK credentials grants the role. To review applications, the current verified account's UID and email must match the grant.

`schoolRegistry/{schoolId}` stores public discovery data for approved schools. The registry includes the school name, email domain, location, theme color, logo, review status, and Google login setting. `schoolDomains/{domain}` reserves each approved school domain. Private `schoolAdministration/{schoolId}` assigns one to three distinct emails at the exact school domain. Approval writes all three documents and updates the pending application in a single transaction. A verified assigned administrator with an established profile can change their school's Google login setting.

New accounts require a verified email at the approved school's exact domain. An account's school ID is fixed after creation. Google authentication is allowed on an approved school when its setting is enabled. Alderline and Cedarbrook are local schools in the internal demo build. Production builds exclude them from school discovery and sign-in while retaining the historical Firebase records.

## Verify Firestore rules locally

Run these commands from the repository root with Java installed. The test uses a Firebase demo project and synthetic accounts.

```sh
rules_runtime="$(mktemp -d)"
npm install --prefix "$rules_runtime" firebase-tools @firebase/rules-unit-testing firebase
COMPASS_FIREBASE_TEST_RUNTIME="$rules_runtime" \
  "$rules_runtime/node_modules/.bin/firebase" emulators:exec \
  --project demo-compass-friends --only firestore \
  'node --test scripts/test_firestore_friends.mjs'
```


New shared gallery uploads go to a private school photo submission until an operator publishes them. Account deletion requests are private and place a temporary write lock on the account. The device that requested deletion checks an opaque receipt containing only the processing status. See the [moderation guide](moderation.md) and [App Store release checks](app-store-readiness.md).
