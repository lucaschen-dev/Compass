import assert from 'node:assert/strict';
import { test } from 'node:test';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { eraseCompassAccount } from './account-deletion.js';

const emulator = Boolean(
  process.env.FIRESTORE_EMULATOR_HOST && process.env.FIREBASE_AUTH_EMULATOR_HOST,
);

test('account deletion clears fixtures, preserves other users and confirms completion',
  { skip: !emulator },
  async () => {
    const app = initializeApp({ projectId: 'demo-compass-deletion' });
    try {
      const database = getFirestore(app);
      const auth = getAuth(app);
      const email = 'leaving@review.example';
      const leaving = await auth.createUser({ email, emailVerified: true });
      const staying = await auth.createUser({ email: 'staying@review.example' });
      const uid = leaving.uid;
      const other = staying.uid;
      const receipt = '0'.repeat(48);
      const jobPath = `accountDeletionRequests/${uid}`;
      const receiptPath = `accountDeletionReceipts/${receipt}`;
      const schoolPath = 'schools/review-fixture';
      const myPost = `${schoolPath}/posts/my-post`;
      const otherPost = `${schoolPath}/posts/other-post`;
      const privatePost = `${schoolPath}/posts/private-post`;
      const customRoom = `${schoolPath}/groupChats/custom-room`;
      const chat = `${schoolPath}/friendRequests/review-pair`;
      const reservation = database.doc('schoolDomains/review.example');
      const erase = {
        [jobPath]: { status: 'pending', receipt },
        [receiptPath]: { status: 'pending' },
        [`users/${uid}`]: { schoolId: 'review-fixture', email },
        [`users/${uid}/schools/review-fixture/blocked/${other}`]: { displayName: 'Peer', targetUid: other },
        [`users/${other}/schools/review-fixture/blocked/${uid}`]: { displayName: 'Student', targetUid: uid },
        [`users/${uid}/schools/review-fixture/threads/thread/messages/message`]: { text: 'Old chat' },
        [`schoolApplications/${uid}`]: { applicantEmail: email, emailDomain: 'review.example' },
        [`schoolApplications/${uid}/catalogueChunks/0`]: { index: 0, bytes: Buffer.from('%PDF-') },
        [`platformAdmins/${uid}`]: { email },
        [`${schoolPath}/directory/${uid}`]: { name: 'Student' },
        [`${schoolPath}/photoSubmissions/pending-album`]: { authorId: uid, status: 'pending' },
        [`${schoolPath}/postSubmissions/pending-post`]: { authorId: uid, status: 'pending' },
        [`${schoolPath}/groupChats/school/messages/mine`]: { senderId: uid, text: 'A school group message' },
        [`${schoolPath}/groupChats/grade-11/messages/mine`]: { senderId: uid, text: 'A grade group message' },
        [`${schoolPath}/groupChats/school/typing/${uid}`]: { name: 'Student' },
        [`${customRoom}/typing/${uid}`]: { name: 'Student' },
        [`${schoolPath}/moderationReports/about`]: { targetUid: uid, reporterId: other },
        [`${schoolPath}/moderationReports/by`]: { targetUid: other, reporterId: uid },
        [myPost]: { authorId: uid },
        [privatePost]: { authorId: 'anonymous', anonymous: true },
        [`${schoolPath}/anonymousPostAuthors/private-post`]: { uid, name: 'Student' },
        [`${privatePost}/replies/comment`]: { authorId: other },
        [`${myPost}/replies/comment`]: { authorId: other },
        [`${otherPost}/replies/comment`]: { authorId: uid },
        [chat]: { participants: [uid, other] },
        [`${chat}/messages/message`]: { senderId: uid, text: 'A direct message' },
      };
      const keep = {
        [`users/${other}`]: { schoolId: 'review-fixture' },
        [otherPost]: { authorId: other },
        [`${otherPost}/replies/other-comment`]: { authorId: other },
        [`${schoolPath}/groupChats/school/messages/other`]: { senderId: other, text: 'A classmate message' },
        [customRoom]: { participants: [uid, other] },
        [`${customRoom}/typing/${other}`]: { name: 'Classmate' },
      };
      const batch = database.batch();
      for (const [path, data] of Object.entries({ ...erase, ...keep })) {
        batch.set(database.doc(path), data);
      }
      batch.set(reservation, { applicationId: uid, schoolId: 'review-fixture' });
      await batch.commit();

      await assert.rejects(
        () => eraseCompassAccount(database, {
          deleteUser: async () => { throw new Error('temporary failure'); },
        }, uid), /temporary failure/,
      );
      assert.equal((await database.doc(jobPath).get()).get('status'), 'pending');
      assert.equal((await database.doc(receiptPath).get()).get('status'), 'pending');
      assert.equal(await eraseCompassAccount(database, auth, uid), true);
      assert.equal(await eraseCompassAccount(database, auth, uid), false);
      assert.equal((await database.doc(jobPath).get()).get('status'), 'completed');
      assert.equal((await database.doc(receiptPath).get()).get('status'), 'completed');
      for (const path of Object.keys(erase).filter((path) =>
        path !== jobPath && path !== receiptPath)) {
        assert.equal((await database.doc(path).get()).exists, false, path);
      }
      for (const path of Object.keys(keep)) {
        assert.equal((await database.doc(path).get()).exists, true, path);
      }
      assert.deepEqual((await reservation.get()).data(), { schoolId: 'review-fixture' });
      await assert.rejects(() => auth.getUser(uid), { code: 'auth/user-not-found' });
      assert.equal((await auth.getUser(other)).uid, other);
    } finally {
      await deleteApp(app);
    }
  },
);
