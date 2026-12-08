# Compass

Compass is a Flutter app for academics and school communities. The hosted preview is available at [Compass](https://compass-lucas.lucasinus.chatgpt.site). The Site is private to its owner and uses ChatGPT sign-in at the hosting boundary.

## Experience

- The welcome screen opens **Find Your School**, a searchable list of approved schools. Pick a school to sign in. **Register** opens the school application form, with email verification at submission. Approved schools display their uploaded logo and chosen color.
- Learners join approved schools by verifying their school email and completing name and grade onboarding. The iPhone and Mac apps use a Compass password. School administrators can enable Google sign-in on the web for verified school email addresses. Existing Google users can use **Forgot password** to set a Compass password for the same account. Sessions survive refresh.
- A school arrival animation moves the school mark into the circular Chat button at the lower right. Reduced-motion preferences are respected.
- **Academics** opens after sign-in. **Community** and **Resources** stay in the main navigation. Chat uses a two-pane workspace where there is room. On phones, the translucent bottom bar reserves the system gesture area and tab changes give haptic feedback.
- **Community** puts posts first, with search and school categories available from the toolbar. Calendar, campus photos, and contacts have shortcuts above the feed. Important posts have their own section.
- Named posts and comments show the author’s Compass profile name to readers at the same school. Anonymous posts display an anonymous label. Their authorship records are private to the author and school administrators. Students can delete their posts. School administrators can review and remove any published post in their school.
- Community includes a **First week** launcher for the calendar, adviser and classroom directory, clubs, and school connections.
- **Campus photos** groups Photo Gallery posts by date. Example albums show how Student Council and Photography Club could use the gallery. School members can submit up to four compressed photos per album. Approved albums appear in the school feed. Members can report posts, comments and messages or block the sender.
- Profiles include a photo, full name, bio, bookmarks, pending posts, and settings. The school's enrolled grade determines grade chat membership.
- Resources brings together school links, dress code, grade guidance, campus life, and the course catalog. Verified school administrators publish and edit their own school’s resource cards. Existing reading progress and course search remain available.
- **Contact** is available from Community and Chat. Students appear by grade, and faculty appear by assigned subject. Search names and open a direct conversation with a listed member of the same school. A member can change directory visibility or block a contact. Opening a conversation again preserves its messages.
- Chat supports text and photos, typing indicators, inline replies, reactions, edits, and undo send. On iPhone and Mac the attachment menu opens above the composer. Press **Enter** to send and **Shift+Enter** to add a line. Messages are stored in Firebase without end-to-end encryption.
- Chat includes the group named for the school and the student's enrolled grade group. School administrators manage those names in **Admin Login → [school] → School groups**. Members can create a group with up to seven other people in their school and rename groups they own. Open a conversation’s menu to pin or mute it.
- The local preview still includes sample direct and group conversations, swipe-to-reply, reactions, drafts, and local photo attachments.
- **Academics** opens the student home, with a short list for assignments, attendance, and classes. Students can submit online work, see individual course grades, and open published term report cards. Missed online work counts as zero until graded. Offline work counts once scored.
- **Community** separates Important and Regular posts and uses categories created by each school’s administrators. Open **Bookmarks** in Profile to revisit bookmarked posts. Student accounts are tied to their verified school.

- **Academics → Attendance** shows one summary for the student across all classes. Each school day counts once, and the history shows which course recorded each mark.
- In an online assignment, **Submit work → Upload file** attaches one file up to 3 MiB. Students can submit a file, an answer or a link. Staff can open the attachment with the submission.
- Posts go through a text check before submission. In **Admin Login → [school] → Post review**, school administrators can require their approval for new text posts, review pending posts and photo albums, and publish or reject them. Automatic text checks run with either setting. **Settings → Post review (Demo)** previews the workflow locally.
- **Community → Calendar** opens the school calendar. **Resources → Graduation requirements** opens the credit checklist. The calendar provides **Month**, **Week**, and **Day** views, day agendas, event details, and local ICS import. Graduation requirements use the existing manual calculations.

## School registration and email

Production starts with an empty catalogue until the first real school is approved. Alderline and Cedarbrook run locally in the internal build. Start it with `flutter run --dart-define=demo=true` and hold the Compass wordmark for ten seconds to open the demo picker.

Applications and their private attachments are saved in Firestore on Spark. Platform admins review them in **Applications**. A school approval records one to three school administrator emails. The optional email notifier requires a separate mail provider and Cloud Functions. [School registration and review setup](docs/school-registration.md)

### Branded account emails

The [account email Worker](server/email/wrangler.jsonc) uses Resend for delivery and Firebase Auth for verification and password reset links. It embeds the Compass logo in both messages. Verification requires the user's Firebase sign-in token and sends to that account's unverified email. Password reset accepts a typed email, limits requests by IP and address, and gives the same response whether the account exists or not. Deploy the Worker separately from the private Site so installed apps can reach it.

Store `RESEND_API_KEY` and `FIREBASE_LINK_SIGNER` as Cloudflare Worker secrets. Use a sending-only Resend key for the verified sender domain and a dedicated Google service account with the project permission `firebaseauth.users.sendEmail`. The signer secret holds that account's JSON credential.

Release builds use the production Worker by default. Buttons in both emails open Firebase's public account pages. After verifying, return to Compass and select **I verified my email**. Debug builds use Firebase's built-in email. To override either Worker URL, set `COMPASS_VERIFICATION_ENDPOINT` or `COMPASS_PASSWORD_RESET_ENDPOINT` for `npm run build` or pass the setting as a Flutter `--dart-define`. An empty override selects Firebase's built-in email for that action.

See [Moderation](docs/moderation.md) for handling reports and photo submissions.

### Chat notifications

Students enable alerts in **Settings → Message notifications**. Muted conversations stay in Chat without sending alerts. Notifications use a generic preview and an account-scoped Firebase installation registration. Deploy `notifyDirectChat` and `notifyGroupChat` from the `chat-notifications` codebase.

For Apple builds, use an APNs-enabled provisioning profile and upload the matching APNs credential to the app in Firebase. For a push-enabled Xcode build, set `COMPASS_IOS_SIGNING_ENTITLEMENTS=Runner/Push.entitlements` on iOS or `COMPASS_MACOS_SIGNING_ENTITLEMENTS=Runner/Push.entitlements` on macOS. Set `COMPASS_APS_ENVIRONMENT` to the environment in the provisioning profile. Apple targets load Firebase from their bundled `GoogleService-Info.plist`, which must match the signed bundle identifier. For the web build, set `COMPASS_WEB_PUSH_KEY` to the project's public Web Push key.

## Calendar subscriptions

On the first visit to **School calendar**, Compass asks for the student's own private WebCal/HTTPS link. Connecting succeeds only after a valid feed is fetched and saved. It refreshes when the calendar opens or resumes and every 15 minutes while that page remains open; it does not run a background service after the app closes. Manual refresh is also available. If an update fails, the last successful snapshot remains visible. A file import is a snapshot until a subscription is connected.

The hosted app fetches calendars through a same-origin Cloudflare Worker, avoiding browser CORS restrictions. The gateway requires the hosting platform's authenticated identity, permits only known hosted calendar providers, rejects redirects and non-HTTPS destinations, limits request/feed sizes, applies a timeout, forwards no visitor credentials, and returns `private, no-store`. Native builds can fetch the same allowed HTTPS providers directly. Supported providers are MySchoolApp, Google Calendar, Outlook, and public iCloud calendar hosts. Other providers can use file import until explicitly supported.

Imports are limited to 512 KB and 2,000 expanded events. The parser handles all-day exclusive end dates, timed events, IANA timezones, cancellations, revised entries, folded text, and escaped HTML entities. Recurring event rules/overrides must currently be exported as individual occurrences. Timezone transition rules are not calendar events.

Private subscription URLs and ICS snapshots stay in the browser's school- and account-scoped local storage and are never bundled into source or published assets. Calendar content is fetched on demand and is not retained by the gateway. Keep subscription URLs private. Disconnecting retains a snapshot; **Use sample calendar** removes the current account's import.

Calendar events do not automatically change requirement completion. Event-to-course matching for `requirementsChecklist` remains future work.

## Data separation

Storage follows `compass.preview.<school-id>...`. Reading progress and requirements use school-scoped device keys. Sample contacts, private calendar subscriptions and chat caches use account-scoped keys. Direct conversations use a school-scoped conversation pair in Firestore. Sample contacts never become real friendships. Private profiles remain owner-readable. People can opt into the directory and turn visibility off again. The directory uses the school's verified grade and assigned subjects for grouping. A pre-login calendar is migrated to the first local account only. Appearance applies across the app. Local storage belongs to the browser and origin.

## Develop

```sh
flutter pub get
flutter analyze
flutter test
npm --prefix server ci
npm --prefix server test
```

For browser development with the calendar gateway:

```sh
flutter build web --no-web-resources-cdn
npm --prefix server run dev
```

The dev server listens on `127.0.0.1:8767`. Its demo identity exemption applies only to localhost development and is absent from production builds. Use the printed preview address in a browser. Inter is bundled under the SIL Open Font License; the design uses Light body text, restrained headings, and a code-native outline compass mark.

## Publish

`.openai/hosting.json` retains the existing Site identity. Run `npm run build` to build Flutter, package separate static assets with the Cloudflare Vite plugin, and emit the Worker at `dist/server/index.js`. Publish through the Sites source/version workflow; keep the Site's current audience. Source changes are maintained on [GitHub](https://github.com/lucaschen-dev/Compass).


## Privacy, support and App Store release

See the [Privacy Policy](docs/privacy.md), [Compass Support](docs/support.md) and [App Store release checks](docs/app-store-readiness.md).
