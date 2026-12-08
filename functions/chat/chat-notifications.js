import { createHash } from 'node:crypto';
import { getFirestore } from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';
import { onDocumentCreated } from 'firebase-functions/v2/firestore';
import { warn } from 'firebase-functions/logger';

const messages = 'schools/{schoolId}';
const options = { region: 'us-central1', maxInstances: 5, timeoutSeconds: 120 };

export function chatRecipients({ channel, members, profiles, senderId }) {
  const grade = /^grade-(9|10|11|12)$/.exec(channel ?? '')?.[1];
  return profiles.filter((profile) =>
    profile.uid !== senderId &&
    (channel === 'school' || (grade ? profile.grade === Number(grade) : members.includes(profile.uid))));
}

async function deliver(event, group) {
  const snapshot = event.data;
  const message = snapshot?.data();
  if (!message?.senderId || message.unsentAt) return;
  const { schoolId } = event.params;
  const db = getFirestore();
  const groupId = group ? snapshot.ref.parent.parent.id : null;
  const classId = /^class-([A-Za-z0-9_:-]{1,128})$/.exec(groupId ?? '')?.[1];
  const builtIn = groupId === 'school' || /^grade-(9|10|11|12)$/.test(groupId ?? '');
  const thread = builtIn || classId ? null : (await snapshot.ref.parent.parent.get()).data();
  const members = classId
    ? (await db.collection(`schools/${schoolId}/classSections/${classId}/members`)
      .where('role', 'in', ['student', 'teacher']).get()).docs.map((doc) => doc.id)
    : thread?.participants;
  if (!builtIn && (!Array.isArray(members) || !members.includes(message.senderId) ||
      (!group && thread.status !== 'accepted'))) return;
  const users = db.collection('users');
  const profiles = builtIn
    ? (await users.where('schoolId', '==', schoolId).get()).docs
    : await db.getAll(...members.map((id) => users.doc(id)));
  const recipients = chatRecipients({
    channel: groupId,
    members: members ?? [],
    senderId: message.senderId,
    profiles: profiles.filter((doc) => doc.get('schoolId') === schoolId)
      .map((doc) => ({ ...doc.data(), uid: doc.id })),
  });
  const targets = new Map();
  const conversationId = group ? `campus:${groupId}` : message.senderId;
  const sender = users.doc(message.senderId).collection('schools').doc(schoolId);
  for (let start = 0; start < recipients.length; start += 20) {
    await Promise.all(recipients.slice(start, start + 20).map(async ({uid}) => {
      const prefs = users.doc(uid).collection('schools').doc(schoolId);
      const checks = [
        db.collection('accountDeletionRequests').doc(uid),
        prefs.collection('chatPreferences').doc(conversationId),
        prefs.collection('blocked').doc(message.senderId),
      ];
      if (!group) checks.push(sender.collection('blocked').doc(uid));
      const [deleting, preference, blocked, reverseBlock] = await db.getAll(...checks);
      if (deleting.exists || preference.get('muted') === true || blocked.exists || reverseBlock?.exists) return;
      const devices = await prefs.collection('pushDevices').get();
      for (const device of devices.docs) {
        const fid = device.get('fid');
        if (typeof fid === 'string') targets.set(fid, { device, uid });
      }
    }));
  }
  const entries = [...targets.entries()];
  const body = group ? 'You have a new group message.' : 'You have a new message.';
  const collapseId = createHash('sha256').update(snapshot.ref.path).digest('hex').slice(0, 32);
  for (let start = 0; start < entries.length; start += 500) {
    const batch = entries.slice(start, start + 500);
    const result = await getMessaging().sendEach(batch.map(([fid, target]) => ({
      fid,
      notification: { title: 'Compass', body },
      data: { schoolId, recipientId: target.uid, conversationId },
      apns: { headers: { 'apns-collapse-id': collapseId } },
      android: { notification: { tag: collapseId } },
      webpush: { notification: { tag: collapseId } },
    })));
    const failures = new Map();
    for (const response of result.responses) {
      if (response.success) continue;
      const code = response.error?.code ?? 'unknown';
      failures.set(code, (failures.get(code) ?? 0) + 1);
    }
    if (failures.size) warn('Chat push delivery failed', { failures: Object.fromEntries(failures) });
    await Promise.all(result.responses.map((response, index) => {
      if (!['messaging/registration-token-not-registered', 'messaging/invalid-registration-token'].includes(response.error?.code)) return null;
      const { device } = batch[index][1];
      return device.ref.delete({ lastUpdateTime: device.updateTime }).catch(() => {});
    }));
  }
}

export const notifyDirectChat = onDocumentCreated(
  { ...options, document: `${messages}/friendRequests/{pairId}/messages/{messageId}` },
  (event) => deliver(event, false),
);
export const notifyGroupChat = onDocumentCreated(
  { ...options, document: `${messages}/groupChats/{roomId}/messages/{messageId}` },
  (event) => deliver(event, true),
);
