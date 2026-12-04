# Compass plan

Continue the existing Flutter app and preserve school-scoped data.

## Current iteration

- Minimal outline Compass branding and restrained Inter Light typography. Compass is centered at the top of the welcome; Find Your School is centered on the page. No welcome artwork or promotional small text.
- Alphabetical searchable school picker for Alderline and Cedarbrook.
- Firebase sign-in for the two fictional schools, including Google sign-in and name/grade onboarding. Setup and recovery email delivery is pending.
- The school mark moves into the circular Chat button during arrival, with reduced-motion support. Desktop navigation selects the full icon-and-label row.
- Academics opens the student home with a short list for assignments, attendance, and classes. Course pages include bulletins, topics, assignments, individual grades, and student submissions with optional files. Attendance shows a single summary across classes.
- Community puts posts first, with a compact toolbar and school shortcuts. Calendar, photos, contacts, clubs, and events remain accessible from Community.
- First week on Community links to the calendar, advisers and classrooms, clubs, and school connections.
- Campus photos collects dated Photo Gallery posts, with sample organization albums and compressed school-shared uploads.
- A centered editable profile with Posts/Saved/About sections and a Privacy screen for blocked demo chats.
- Resources uses a responsive card board for campus references and course information, with school-owned links managed through Firebase.
- Contact splits the school directory into Faculty and Student and opens a direct conversation from search. Name visibility and school blocks are managed per account. A school crest anchors the chat button on iPhone and Mac.
- School administrators manage Community post categories. Important posts appear in their own section, and Profile keeps bookmarks.
- Chat includes the school and enrolled grade groups, plus groups created by school members. School administrators own the school and grade groups. Students can pin and mute individual conversations or groups.
- Every post passes the text check. School administrators can enable a private review queue for text posts. They can also review photo albums.
- The registration form explains square logo requirements and previews the transparent PNG before submission.

- Academics puts the school calendar and manual graduation requirements under Planning. The calendar keeps WebCal, local import, Month/Week/Day views, and offline snapshots.
- Maintain and publish the existing fixed Site, then push the reviewed source changes to GitHub.

## Verification

Review entry/login, Academics, Community, profile/settings, Resources, and Chat at phone and desktop widths in light/dark themes. Check school/account isolation, saved state after restart, incorrect passwords/domains, failed writes, calendar retry/cache behavior, and existing requirement totals. Validate the hosted gateway and static assets after publication. Never commit personal calendar links, imports, or credentials.

[School platform roadmap](docs/school-platform-roadmap.md)

## Later / needs external services

- Configure email setup/recovery and verify real school memberships before using the app for a school rollout.
- Verified organization publishing, reporting and moderation, and end-to-end encryption for real messaging remain future work.
- Calendar events should eventually update completed courses that fulfill `requirementsChecklist`; this iteration does not automate requirement progress.
