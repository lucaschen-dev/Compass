import { getFirestore } from 'firebase-admin/firestore';
import { onDocumentWritten } from 'firebase-functions/v2/firestore';

const impact = /\b(?:school|campus|classes|class|bus|exam|assembly|deadline|registration)\b/i;
const change = /\b(?:closed|closure|cancell?ed|rescheduled|postponed|evacuation|lockdown|(?:due|closes?|ends?) (?:today|tomorrow))\b/i;
const hypothetical = /\b(?:if|maybe|rumou?r|practice|drill|hypothetical)\b/i;

export function classifyPriority({ title = '', body = '', category }) {
  const content = `${title} ${body}`;
  return category !== 'gallery' && !title.includes('?') &&
    !hypothetical.test(content) && impact.test(content) && change.test(content)
    ? 'Important'
    : 'Normal';
}

export const assignPostPriority = onDocumentWritten(
  { document: 'schools/{schoolId}/posts/{postId}', region: 'us-central1', retry: true },
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!after || (before && before.title === after.title &&
        before.body === after.body && before.category === after.category)) return;
    const ref = event.data.after.ref;
    await getFirestore().runTransaction(async (transaction) => {
      const current = (await transaction.get(ref)).data();
      if (!current) return;
      const priority = classifyPriority(current);
      if (current.priority !== priority) transaction.update(ref, { priority });
    });
  },
);
