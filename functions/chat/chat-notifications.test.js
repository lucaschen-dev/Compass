import assert from 'node:assert/strict';
import { test } from 'node:test';
import { chatRecipients } from './chat-notifications.js';

test('grade and direct notifications target only the intended classmates', () => {
  const profiles = [
    {uid: 'sender', grade: 11},
    {uid: 'classmate', grade: 11},
    {uid: 'otherGrade', grade: 10},
  ];
  const recipients = (channel, members = []) =>
    chatRecipients({channel, members, profiles, senderId: 'sender'}).map(({uid}) => uid);
  assert.deepEqual(recipients('school'), ['classmate', 'otherGrade']);
  assert.deepEqual(recipients('grade-11'), ['classmate']);
  assert.deepEqual(recipients('custom-group', ['sender', 'otherGrade']), ['otherGrade']);
  assert.deepEqual(recipients(null, ['sender', 'classmate']), ['classmate']);
});
