# Firestore schema

Compass uses Firebase project `compass-database-480ea`. Firebase Auth owns email and password. Firestore does not store password hashes, and personal calendar URLs or imports never leave the device.

Guide text, course catalogs, graduation requirements, club and event definitions, and sample classmates ship in the app. Firestore stores the school catalog stubs, private user profiles and state, opt-in directory entries, friend requests, friend messages, shared posts and replies, and each account’s older demo chat backup.

## Collections

```text
schools/{schoolId}
schools/{schoolId}/resources/{resourceId}
users/{uid}
users/{uid}/schools/{schoolId}
schools/{schoolId}/directory/{uid}
schools/{schoolId}/friendRequests/{pairId}
schools/{schoolId}/friendRequests/{pairId}/messages/{messageId}
schools/{schoolId}/posts/{postId}
schools/{schoolId}/posts/{postId}/replies/{replyId}
schools/{schoolId}/communitySettings/postReview
schools/{schoolId}/postSubmissions/{postId}
schools/{schoolId}/groupChats/{roomId}/messages/{messageId}
users/{uid}/schools/{schoolId}/threads/{threadId}
users/{uid}/schools/{schoolId}/threads/{threadId}/messages/{messageId}
```

`schoolId` comes from the approved school registry for new accounts. The private state document is `users/{uid}/schools/{schoolId}`.

## Documents

**School catalog** (`schools/alderline`, `schools/cedarbrook`): `id`, `name`, `location`, `initials`, `emailDomain`.

**Profile** (`users/{uid}`): `email`, `name`, `grade`, `schoolId`, `updatedAt`. New accounts must verify an email at the exact approved school domain, using a Compass password or the Google option on the web. Retired demo school profiles remain available to their existing members. The account’s school is fixed after profile creation.

**School resource** (`schools/{schoolId}/resources/{resourceId}`): `title` (up to 90 characters), `summary` (up to 360 characters), `category`, `url` (HTTPS), and `updatedAt` (server timestamp). The board listens to the school’s cards ordered by title. Active, verified members of the approved school can read its cards. Only its assigned school administrators can publish, edit, or remove cards.

### Schoolwork pilot

- `schools/{schoolId}/classSections/{classId}` stores a class title and term. The school office creates classes.
- `classSections/{classId}/members/{uid}` stores a name and a class role of teacher, student, or guardian. A guardian record links to one class student. Roster changes write the member and that account’s `academicAccess/{uid}/classes/{classId}` pointer in one batch. The pointer lists class IDs for that account. Class membership authorizes Teacher, Student, and Parent views. A linked guardian can read their student’s individual roster record for the name displayed in the Parent home.
- `classSections/{classId}/attendance/{date}/records/{studentUid}` stores one status per class, student, and date. Each write includes the actor, server time, and indexed `attendanceScope` of `schoolId:studentUid`. Students query their scope across classes to see one summary. Each date contributes one status.
- `classSections/{classId}/materials/{materialId}` stores class announcements, syllabus entries, and topics. Class staff publish text or an HTTPS link. Current class members and linked guardians can read the materials.
- `classSections/{classId}/assignments/{assignmentId}` stores instructions, a due date, an optional absolute deadline, and online or offline delivery. Each student submits text, an HTTPS link, or one attachment in their own `submissions/{studentUid}` document. The submission and file bytes commit together. Files up to 3 MiB use up to four `assignmentFiles/{part}` documents under the submission. The first server-confirmed receipt time survives resubmission. Staff publish a score and feedback in `feedback/{studentUid}` for the current revision.
- `classSections/{classId}/gradeCategories/{categoryId}` stores class-specific category names and percentage weights. An assignment references a category and its maximum points. Feedback stores points earned, the denominator used to score the work, and the current submission revision or the offline scoring marker. The course view aggregates scored work by category and applies category weights. A missed online deadline contributes zero until a teacher posts a score. Offline work enters the grade calculation when a teacher scores it.
- `classSections/{classId}/courseGrades/{studentUid}` stores a final course score. Students and their linked guardians can read it after the office publishes `reportCardTerms/{termId}` for that term. The term key derives from the class’s term label. Teachers can set final scores for their own roster before publication.

The student home shows data for the signed-in student's enrolled classes. The Mac and iPhone demos use fictional local records. The legacy roster and grade documents remain readable under their existing membership rules.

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

**Direct conversation** (`schools/{schoolId}/friendRequests/{pairId}`): sorted `participants` (two Firebase UIDs), `senderId`, `recipientId`, validated display names, `status`, `createdAt`, and `updatedAt`. A verified school member can open a listed contact as an accepted pair. Existing pairs and messages use the same IDs. Older clients can still complete pending invitations. School blocks prevent opening new pairs and sending messages.

**Faculty assignments** (`schools/{schoolId}/facultyAssignments/{classId}:{uid}`): a school administrator maintains a faculty listing for each teaching appointment as part of class enrollment. Contact matches those UIDs to members whose names are listed in the directory.

**Post categories** (`schools/{schoolId}/postCategories/{categoryId}`): `name`, `active`, and `updatedAt`. School administrators can create, rename, or remove a category from the picker. Posts can carry an optional `categoryId` validated within the author’s school.

**Post review** uses `communitySettings/postReview` for the school administrator's `required` setting. When enabled, a text post goes into `postSubmissions/{postId}` with the proposed post and its status. The author can read their submissions. School administrators can list pending submissions and confirm an approval in the same write batch that publishes the matching post. A rejection stays in the private queue. Photo albums use the existing `photoSubmissions` queue, and an approval removes the private copy of the photos after publishing them. Firestore checks post text for the school vocabulary in both publication paths.

**Group chat** uses fixed room IDs `school` and `grade-9` through `grade-12`. School administrators can name these rooms. The school name is the default for the school room. A member-created room records its `ownerId` and up to eight `participants`, including the creator. Only the creator can rename it. Firestore checks active school membership plus grade or room membership. Message queries read up to 50 at a time.

**Conversation settings** in `users/{uid}/schools/{schoolId}/chatPreferences/{conversationId}` store the account's `pinned` and `muted` flags. The push functions read these flags before sending. The same private school scope stores opt-in `pushDevices/{deviceId}` with Firebase installation IDs.

**Friend message** (`schools/{schoolId}/friendRequests/{pairId}/messages/{messageId}`): `senderId`, `text` (up to 4,000 characters), and `createdAt` (server timestamp). A message can include a same-conversation `replyTo` reference or a resized `photo` of up to 256 KiB. Only participants in an accepted conversation at the same school can read messages. Each participant manages their own entry in `reactions`. The sender can append up to five edits to `editHistory` within 15 minutes or replace the message with an `unsentAt` marker within two minutes. Undoing a send clears the text, photo, edit history and reactions. The ID starts with the sender's UID so retrying with the same ID delivers one message. The conversation listens to up to 50 recent messages and uses timestamp and ID cursors for earlier pages. Firebase stores the messages without end-to-end encryption.

**Post:** `id`, `authorId` (the Auth uid), `title`, `body`, `category`, `subtag`, `at`, `anonymous`, `priority`, `askedPerson`, `photos`, `likes`. Replies are separate documents. Photo Gallery posts can embed up to four compressed base64 photos (160,000 characters each). Compass rebuilds shared photos from pixels, omitting original metadata. Photos attached to non-gallery posts and demo chats stay on the device.

**Reply:** `id`, `author`, `authorId`, `body`, `at`.

**Legacy demo thread:** `id`, `title`, `participantIds`, `group`, `unread`, `pinned`, `muted`, `archived`, `left`, `updatedAt`. Drafts stay on the device. Demo contact IDs are display metadata. The UID in the path owns the backup and is the only account allowed to read it.

**Legacy demo message:** `id`, `senderId`, `text`, `createdAt`, `replyTo`, `reaction`, `unsent`, `edited`. Delete-for-me hides the message on the current device.

## Sync

The app hydrates private state once at sign-in into SharedPreferences and the in-memory controllers. Later edits write through after a short debounce. Home reloads when its local cache is older than five minutes. An open friend conversation listens for new messages until the screen closes. Sending requires a Firestore acknowledgement, and the composer retains failed drafts for retry.

## Rules

Profile and private state are limited to `request.auth.uid`. Directory reads require matching school membership. A directory owner can publish only their current profile name. Friend request queries must filter by the signed-in UID in `participants`. Rules verify the request participants, their school, the sender name, and who can accept, decline, or cancel. Friend message reads and sends require an accepted conversation and matching school membership for both accounts. Message queries must specify a limit of 50 or less. Posts and replies require the user’s school to match. Authors may edit their own posts and replies. A post owner can remove replies when deleting their post. Legacy demo backup access requires the matching school and account UID in its path. The former shared demo chat path is denied because demo IDs do not establish historical participants. Calendar and password fields are rejected. Rules are in `firestore.rules`.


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
