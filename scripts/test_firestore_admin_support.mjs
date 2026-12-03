import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {createRequire} from 'node:module';
import {join} from 'node:path';
import {after, before, test} from 'node:test';

const runtime = process.env.COMPASS_FIREBASE_TEST_RUNTIME;
const require = createRequire(runtime ? join(runtime, 'package.json') : import.meta.url);
const {assertFails, assertSucceeds, initializeTestEnvironment} = require('@firebase/rules-unit-testing');
const {
  collection, deleteDoc, doc, getDoc, getDocs, orderBy, query, runTransaction,
  serverTimestamp, setDoc, setLogLevel, Timestamp, updateDoc,
} = require('firebase/firestore');
setLogLevel('silent');

const projectId = 'demo-compass-admin-support';
const schoolId = 'harbor-high';
const schoolPath = `schoolRegistry/${schoolId}`;
const adminPath = `schoolAdministration/${schoolId}`;
let environment;

before(async () => {
  environment = await initializeTestEnvironment({
    projectId,
    firestore: {rules: await readFile('firestore.rules', 'utf8')},
  });
  await environment.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, schoolPath), {status: 'approved', emailDomain: 'harbor.example', allowGoogleSignIn: false});
    await setDoc(doc(db, adminPath), {emailDomain: 'harbor.example', adminEmails: ['admin@harbor.example']});
  });
});
after(async () => environment?.cleanup());

function schoolAccount(name, {verified = true, provider = 'password'} = {}) {
  return environment.authenticatedContext(`fixture-${name}`, {
    email: `${name}@harbor.example`,
    email_verified: verified,
    firebase: {sign_in_provider: provider},
  }).firestore();
}

test('assigned administrators can manage their school before creating a student profile', async () => {
  const admin = schoolAccount('admin');
  const googleAdmin = schoolAccount('admin', {provider:'google.com'});
  const student = schoolAccount('student');
  const unverifiedAdmin = schoolAccount('admin', {verified:false});
  await assertSucceeds(getDoc(doc(admin, adminPath)));
  await assertFails(getDoc(doc(student, adminPath)));
  await assertFails(getDoc(doc(unverifiedAdmin, adminPath)));
  await assertFails(getDoc(doc(googleAdmin, adminPath)));
  await assertFails(updateDoc(doc(student, schoolPath), {allowGoogleSignIn: true}));
  await assertFails(updateDoc(doc(admin, schoolPath), {name:'Another school'}));
  await assertSucceeds(updateDoc(doc(admin, schoolPath), {allowGoogleSignIn: true}));
  await assertSucceeds(getDoc(doc(googleAdmin, adminPath)));
});

test('the signed-out support transaction stores just one bounded private message', async () => {
  const publicDb = environment.unauthenticatedContext().firestore();
  const receiver = doc(publicDb, 'supportRequests/fixtureSupport000001');
  const form = {subject:'Login help', body:'Example text.', createdAt:serverTimestamp()};
  await assertFails(setDoc(receiver, {...form, subject:'  '}));
  await assertFails(setDoc(receiver, {...form, body:'x'.repeat(4001)}));
  await assertFails(setDoc(receiver, {...form, email:'student@harbor.example'}));
  await assertSucceeds(runTransaction(publicDb, async (transaction) => {
    transaction.set(receiver, form);
  }));
  await assertFails(getDoc(receiver));
  await assertFails(updateDoc(receiver, {body:'Changed'}));
  await environment.withSecurityRulesDisabled(async (context) => {
    const data = (await getDoc(doc(context.firestore(), receiver.path))).data();
    assert.deepEqual(Object.keys(data).sort(), ['body','createdAt','subject']);
    assert.equal(data.body, form.body);
  });
});

test('only assigned support operators can read previously submitted support messages', async () => {
  const messageCollection = 'supportRequests';
  const earlierId = 'fixtureSupport000002';
  const newestId = 'fixtureSupport000003';
  await environment.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await Promise.all([
      setDoc(doc(db, 'platformAdmins/fixture-operator'), {
        email: 'operator@harbor.example', canReadSupport: true,
      }),
      setDoc(doc(db, 'platformAdmins/fixture-reviewer'), {
        email: 'reviewer@harbor.example',
      }),
      setDoc(doc(db, messageCollection, earlierId), {
        subject: 'Earlier', body: 'First message.', createdAt: Timestamp.fromMillis(1000),
      }),
      setDoc(doc(db, messageCollection, newestId), {
        subject: 'Latest', body: 'Second message.', createdAt: Timestamp.fromMillis(Date.now() + 60000),
      }),
    ]);
  });
  const messages = (db) => getDocs(query(collection(db, messageCollection), orderBy('createdAt', 'desc')));
  const operator = schoolAccount('operator');
  const listed = await assertSucceeds(messages(operator));
  assert.equal(listed.docs[0].id, newestId);
  assert.equal(listed.docs.find((message) => message.id === earlierId)?.data().body, 'First message.');
  await assertSucceeds(getDoc(doc(operator, messageCollection, earlierId)));
  await assertFails(messages(schoolAccount('reviewer')));
  await assertFails(messages(schoolAccount('admin')));
  await assertFails(messages(schoolAccount('operator', {verified: false})));
  await assertFails(messages(environment.unauthenticatedContext().firestore()));
  await assertFails(updateDoc(doc(operator, messageCollection, earlierId), {body: 'Changed'}));
  await assertFails(deleteDoc(doc(operator, messageCollection, earlierId)));
});
