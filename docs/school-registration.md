# School registration and review

Start at **Find Your School**. Select an approved school to sign in or select **Register** at the bottom to open the school application form. The form accepts the applicant's name and email, school name, school email domain, theme color, teacher contact name and school email, WebCal confirmation, a logo, and a course catalogue PDF. Compass verifies the applicant's email at submission through Firebase. School logos accept PNG and JPEG files up to 256 KiB. Catalogues accept PDFs up to 6 MiB.

Enable **Email/Password** under Authentication → Sign-in method in Firebase Console. The sign-up and reset flows use the built-in verification and password-reset emails on Spark. In Authentication → Templates, configure the supported sender and subject fields and verify delivery to a test school mailbox.

## Review applications

Platform reviewers open **Find Your School → Register → Applications** and sign in with their verified Compass account. To grant an account reviewer access, a trusted operator can use existing Google Cloud application-default credentials from the repository root.

```sh
npm --prefix functions ci
node functions/grant-platform-admin.js PROJECT_ID VERIFIED_EMAIL
```

The command finds the verified Firebase account and creates a private UID-scoped grant. Run it for each approved platform reviewer. Revoke access by removing that account's grant from `platformAdmins` in Firebase Console. Project administrators can also inspect application documents in Firebase Console under `schoolApplications`.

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

Firestore stores the logo and course PDF with the application. The PDF is split into 512 KiB chunks to stay inside Firestore's document and batched-request limits. The form and its chunks submit in one batch. Only the applicant and granted platform reviewers can read them. School approval publishes a copy of the logo for discovery. The original PDF and contact details stay private.

Deploy `firestore.rules` and `firestore.indexes.json` together. The index exemptions keep raw attachment fields out of indexes. Monitor the shared Spark database allowance of 1 GiB stored data, 50,000 reads and 20,000 writes per day, and 10 GiB per month of outbound transfer. These attachments share that allowance with the rest of Compass. [Firestore quotas](https://firebase.google.com/docs/firestore/quotas)

## Optional reviewer email

Firebase's verification templates verify sign-ins. A notification for a new school application uses a configured sender, such as the existing Resend integration. It remains optional since the Compass review queue works without email delivery. The production Firebase Functions integration requires the Blaze plan and its own sender and secret configuration.
