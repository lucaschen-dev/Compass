# School registration and review

Start at **Find Your School**. Students select an approved school to sign in. **Register** opens the school application form. Enter your school name, your name, and your school email. If someone else is the school contact, select **Use a different school contact** and give their name and school email. Compass uses the school contact's email domain for student sign-in. Role, location, and school color are optional. Confirm WebCal and attach the school logo and course catalogue PDF before submitting.

Applicants verify their email when they submit. Existing Compass users can sign in or reset their password using the same address. Enable **Email/Password** under Authentication → Sign-in method in Firebase Console. Production verification and password reset emails use the Compass email Worker and link to Firebase's public account pages.

## Review applications

Platform reviewers use **Admin Login** on the welcome page, then open **School applications**. To grant an account reviewer access, a trusted operator can use existing Google Cloud application-default credentials from the repository root.

```sh
npm --prefix functions ci
node functions/grant-platform-admin.js PROJECT_ID VERIFIED_EMAIL
```

The command finds the verified Firebase account and creates a private UID-scoped grant. Run it for each approved platform reviewer. Revoke access by removing that account's grant from `platformAdmins` in Firebase Console. Project administrators can also inspect application documents in Firebase Console under `schoolApplications`.

An approved support operator can open **Support inbox** after **Admin Login**. Set the boolean `canReadSupport` to true on that operator's existing `platformAdmins` grant to give them access.

Review the school's authority, WebCal availability and uploaded attachments. Reject an application or approve it with one to three verified-domain school administrator addresses. Approval publishes the school, reserves its domain and assigns its administrators in one transaction. The school appears in **Find Your School** on its next load.

An operator with Admin SDK access can use the command-line fallback. The approval command uses the contact teacher as the first school administrator unless explicitly supplied one to three other school administrator addresses.

```sh
node functions/review-school.js PROJECT_ID APPLICATION_ID approve
node functions/review-school.js PROJECT_ID APPLICATION_ID reject
```

Approval requires the logo, WebCal confirmation and a complete uploaded catalogue. Older application records remain readable and can be rejected. A school's course catalogue PDF stays attached to the private application for review.

## School login settings

New members verify their email at the school's exact domain. School administrators sign in with a verified account at an assigned address and can enable Google login for their school. The sign-up flow keeps the exact-domain check for Google. Eligible Google users can set or reset a Compass password for their existing account.

## Spark attachments

School logos accept square PNG, JPEG, or WebP files up to 20 MiB. Compass clears plain backgrounds and preserves existing transparency, then saves a PNG up to 256 KiB. Course catalogues accept PDFs up to 20 MiB. Firestore stores the PDF in 512 KiB chunks, uploaded in small batches. The application appears in the review queue once all chunks are confirmed. Only the applicant and granted platform reviewers can read the submitted attachments. School approval publishes the resized logo for discovery. The PDF and contact details stay private.

Deploy `firestore.rules` and `firestore.indexes.json` together. The index exemptions keep raw attachment fields out of indexes. Monitor the shared Spark database allowance of 1 GiB stored data, 50,000 reads and 20,000 writes per day, and 10 GiB per month of outbound transfer. These attachments share that allowance with the rest of Compass. [Firestore quotas](https://firebase.google.com/docs/firestore/quotas)

## Optional reviewer email

Firebase's verification templates verify sign-ins. A notification for a new school application uses a configured sender, such as the existing Resend integration. It remains optional since the Compass review queue works without email delivery. The production Firebase Functions integration requires the Blaze plan and its own sender and secret configuration.
