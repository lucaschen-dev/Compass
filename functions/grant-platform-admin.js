import { applicationDefault, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';

const [projectId, email, ...extra] = process.argv.slice(2);
if (!projectId || !email || !/^[^\s@]+@[^\s@]+$/.test(email) || extra.length) {
  process.stderr.write('Usage: node grant-platform-admin.js PROJECT_ID VERIFIED_EMAIL\n');
  process.exit(2);
}
if ((process.env.FIRESTORE_EMULATOR_HOST || process.env.FIREBASE_AUTH_EMULATOR_HOST) &&
    (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST ||
      !projectId.startsWith('demo-'))) {
  throw new Error('Use both emulators and a demo project ID for test grants.');
}

const app = initializeApp({ credential: applicationDefault(), projectId });
const user = await getAuth(app).getUserByEmail(email);
if (!user.emailVerified || !user.email || user.disabled) {
  throw new Error('The Firebase account must be active and have a verified email.');
}

await getFirestore(app).collection('platformAdmins').doc(user.uid).set({
  email: user.email.toLowerCase(),
});
process.stdout.write('Platform reviewer access granted.\n');
