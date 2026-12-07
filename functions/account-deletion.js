import { FieldValue, Timestamp } from 'firebase-admin/firestore';

const tombstoneHours = 24;

async function deleteMatches(query, remove) {
  for (;;) {
    const found = await query.limit(100).get();
    if (found.empty) return;
    for (const document of found.docs) await remove(document.ref);
  }
}

export async function eraseCompassAccount(database, auth, uid) {
  const jobs = database.collection('accountDeletionRequests');
  const job = jobs.doc(uid);
  const request = await job.get();
  if (!request.exists || request.get('status') !== 'pending') return false;

  const user = database.collection('users').doc(uid);
  const profile = await user.get();
  const schoolId = profile.get('schoolId');
  if (typeof schoolId === 'string') {
    const school = database.collection('schools').doc(schoolId);
    await deleteMatches(school.collection('posts').where('authorId', '==', uid),
      (ref) => database.recursiveDelete(ref));
    await deleteMatches(school.collection('anonymousPostAuthors').where('uid', '==', uid),
      async (ref) => {
        await database.recursiveDelete(school.collection('posts').doc(ref.id));
        await ref.delete();
      });
    await deleteMatches(school.collection('friendRequests')
      .where('participants', 'array-contains', uid),
    (ref) => database.recursiveDelete(ref));

    await deleteMatches(school.collection('photoSubmissions')
      .where('authorId', '==', uid), (ref) => ref.delete());
    await deleteMatches(school.collection('postSubmissions')
      .where('authorId', '==', uid), (ref) => ref.delete());
    const groups = school.collection('groupChats');
    for (const roomId of ['school', 'grade-9', 'grade-10', 'grade-11', 'grade-12']) {
      const room = groups.doc(roomId);
      await deleteMatches(room.collection('messages').where('senderId', '==', uid),
        (ref) => ref.delete());
      await room.collection('typing').doc(uid).delete();
    }
    const joinedGroups = await groups.where('participants', 'array-contains', uid).get();
    for (const room of joinedGroups.docs) {
      await room.ref.collection('typing').doc(uid).delete();
    }
    const reports = school.collection('moderationReports');
    await deleteMatches(reports.where('reporterId', '==', uid), (ref) => ref.delete());
    await deleteMatches(reports.where('targetUid', '==', uid), (ref) => ref.delete());
    await school.collection('directory').doc(uid).delete();
  }

  await deleteMatches(database.collectionGroup('replies').where('authorId', '==', uid),
    (ref) => ref.delete());
  await deleteMatches(database.collectionGroup('blocked').where('targetUid', '==', uid),
    (ref) => ref.delete());
  const application = database.collection('schoolApplications').doc(uid);
  const domain = (await application.get()).get('emailDomain');
  if (typeof domain === 'string' && domain.length > 0 && !domain.includes('/')) {
    // Keep the approved school's unique domain without the deleted account ID.
    const reservation = database.collection('schoolDomains').doc(domain);
    await database.runTransaction(async (transaction) => {
      const lock = await transaction.get(reservation);
      if (lock.get('applicationId') === uid) {
        transaction.update(reservation, { applicationId: FieldValue.delete() });
      }
    });
  }
  await database.recursiveDelete(application);
  await database.collection('platformAdmins').doc(uid).delete();
  await database.recursiveDelete(user);

  // Leave the write lock behind until old Firebase ID tokens have expired.
  try {
    await auth.deleteUser(uid);
  } catch (error) {
    if (error.code !== 'auth/user-not-found') throw error;
  }
  const batch = database.batch();
  batch.set(job, {
    status: 'completed',
    expiresAt: Timestamp.fromMillis(Date.now() + tombstoneHours * 60 * 60 * 1000),
  });
  batch.set(database.collection('accountDeletionReceipts').doc(request.get('receipt')), {
    status: 'completed',
    expiresAt: Timestamp.fromMillis(Date.now() + 30 * 24 * 60 * 60 * 1000),
  });
  await batch.commit();
  return true;
}

export async function purgeCompletedDeletionRequests(database) {
  await deleteMatches(database.collection('accountDeletionRequests')
    .where('expiresAt', '<=', Timestamp.now()), (ref) => ref.delete());
  await deleteMatches(database.collection('accountDeletionReceipts')
    .where('expiresAt', '<=', Timestamp.now()), (ref) => ref.delete());
}
