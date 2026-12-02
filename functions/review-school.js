import { createHash } from 'node:crypto';
import { applicationDefault, initializeApp } from 'firebase-admin/app';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';

const [projectId, applicationId, action, ...administratorEmails] = process.argv.slice(2);
if (!projectId || !/^[A-Za-z0-9_-]{1,128}$/.test(applicationId ?? '') ||
    !['approve', 'reject'].includes(action) ||
    (action === 'reject' && administratorEmails.length)) {
  process.stderr.write('Usage: node review-school.js PROJECT_ID APPLICATION_ID approve [SCHOOL_ADMIN_EMAIL...] | reject\n');
  process.exit(2);
}

const chunkSize = 512 * 1024;
const maxCatalogueSize = 20 * 1024 * 1024;
const app = initializeApp({ credential: applicationDefault(), projectId });
const database = getFirestore(app);
const application = database.collection('schoolApplications').doc(applicationId);

function emailAtDomain(email, domain) {
  return typeof email === 'string' && email.length <= 254 &&
    /^[^\s@<>]+@[a-z0-9.-]+$/.test(email) && email.split('@')[1] === domain;
}

function verifyUploadedCatalogue(record, chunks) {
  const size = record.catalogueBytesCount;
  if (!Number.isInteger(size) || size < 5 || size > maxCatalogueSize ||
      chunks.length !== Math.ceil(size / chunkSize)) {
    throw new Error('Provide a complete course catalogue PDF before approval.');
  }
  for (const [index, chunk] of chunks.entries()) {
    const { bytes, index: storedIndex } = chunk.data();
    if (chunk.id !== String(index) || storedIndex !== index ||
        !Buffer.isBuffer(bytes) ||
        bytes.length !== Math.min(chunkSize, size - index * chunkSize) ||
        (index === 0 && bytes.subarray(0, 5).toString('ascii') !== '%PDF-')) {
      throw new Error('The course catalogue PDF upload is invalid.');
    }
  }
}

if (action === 'reject') {
  await database.runTransaction(async (transaction) => {
    const pending = await transaction.get(application);
    if (pending.get('status') !== 'pending') {
      throw new Error('Only a pending school application can be reviewed.');
    }
    transaction.update(application, { status: 'rejected', reviewedAt: FieldValue.serverTimestamp() });
  });
  process.stdout.write('School application rejected.\n');
  process.exit(0);
}

const pending = await application.get();
const record = pending.data();
if (!record || record.status !== 'pending') {
  throw new Error('Only a pending school application can be reviewed.');
}
const domain = record.emailDomain;
if (typeof domain !== 'string' || domain.length > 253 ||
    !/^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$/.test(domain) ||
    !emailAtDomain(record.contactEmail?.toLowerCase(), domain)) {
  throw new Error('This application has invalid school contact details.');
}
if (record.webcalConfirmed !== true || !Buffer.isBuffer(record.logo) ||
    record.logo.length === 0 || record.logo.length > 256 * 1024 ||
    !['image/png', 'image/jpeg'].includes(record.logoMimeType)) {
  throw new Error('The school must confirm WebCal and provide its logo before approval.');
}
const admins = (administratorEmails.length ? administratorEmails : [record.contactEmail])
  .map((email) => email.trim().toLowerCase());
if (admins.length > 3 || new Set(admins).size !== admins.length ||
    !admins.every((email) => emailAtDomain(email, domain))) {
  throw new Error('Supply one to three different administrator emails at the school domain.');
}

const registry = database.collection('schoolRegistry');
const reservation = database.collection('schoolDomains').doc(domain);
const schoolId = `school-${createHash('sha256').update(domain).digest('hex').slice(0, 24)}`;
const school = registry.doc(schoolId);
const deletionRequest = database.collection('accountDeletionRequests').doc(applicationId);
const catalogueSize = record.catalogueBytesCount;
if (!Number.isInteger(catalogueSize) || catalogueSize < 5 || catalogueSize > maxCatalogueSize) {
  throw new Error('Provide a complete course catalogue PDF before approval.');
}
// Existing registry entries predate reservations. Catalogue uploads are immutable.
const [earlier, chunks] = await Promise.all([
  registry.where('status', '==', 'approved').where('emailDomain', '==', domain).limit(1).get(),
  application.collection('catalogueChunks').orderBy('index').limit(Math.ceil(catalogueSize / chunkSize)).get(),
]);
if (!earlier.empty) {
  throw new Error('A school with that email domain is already registered.');
}
verifyUploadedCatalogue(record, chunks.docs);

await database.runTransaction(async (transaction) => {
  const [newest, held, sameId, deletion] = await transaction.getAll(
    application, reservation, school, deletionRequest,
  );
  if (!newest.exists || !pending.updateTime.isEqual(newest.updateTime)) {
    throw new Error('The application changed. Review the current application first.');
  }
  if (held.exists || sameId.exists) {
    throw new Error('A school with that email domain is already registered.');
  }
  if (deletion.exists) {
    throw new Error('This applicant requested account deletion.');
  }
  transaction.create(reservation, { applicationId, schoolId });
  transaction.create(database.collection('schoolAdministration').doc(schoolId), {
    emailDomain: domain,
    adminEmails: admins,
  });
  transaction.create(school, {
    status: 'approved',
    name: record.schoolName,
    location: record.location,
    color: record.color,
    emailDomain: domain,
    allowGoogleSignIn: false,
    logo: record.logo,
    logoMimeType: record.logoMimeType,
  });
  transaction.update(application, {
    status: 'approved',
    schoolId,
    reviewedAt: FieldValue.serverTimestamp(),
  });
});
process.stdout.write('School application approved.\n');
