# Compass demo: The Buckley School

A web demo of about 10 minutes. Labels and limits were checked against the source at `76ab8d0` (December 3, 2026), not against the running site.

- [Read this first](#read-this-first)
- [Prep checklist](#prep-checklist)
- [Part 1: Spoken script](#part-1-spoken-script)
- [Part 2: Step-by-step walkthrough](#part-2-step-by-step-walkthrough)
- [If something goes wrong](#if-something-goes-wrong)

## Read this first

**The app was redesigned after the demo was planned.** Older notes use names that no longer exist.

| Older notes say | The app now has |
| --- | --- |
| Home, Guide and Courses tabs | **Academics**, **Community**, **Resources**, plus **Profile**. Chat is the round school-logo button at the lower right. |
| Opens on Home | Opens on **Academics**, headed **My school day** |
| **Register** on the welcome page | **Find Your School**, then **Register** at the bottom of the list |
| Typing the school's email domain | The domain comes from the school contact's email |
| Latest / For you and six fixed categories | **Important** and **Regular posts**. School administrators create the categories. |
| Friend requests and Compass codes | **Contact**. Select a listed person and the chat opens, with nothing to accept. |
| Courses calendar | **Community → Calendar**, or **Resources → School calendar** |

**A new school starts empty.** Alderline and Cedarbrook come with sample content. Buckley will not.

| Area | At Buckley on day one | Plan |
| --- | --- | --- |
| Academics | "Your classes will appear here." The app has no screen for creating classes. | Show it briefly |
| Community | "No regular posts match yet." | Seed two or three posts |
| Calendar | "Sample events", with no events | Import an `.ics` file |
| Resources: built-in cards | Dress code, Grade, Faculty & classrooms, Campus life, Course catalog and Graduation requirements have no school content | Add school links. Don't open these cards. |
| First week: adviser and club links | "No faculty listed yet." and "No clubs match yet." | Show the list. Don't open these two. |

**Register Buckley before demo day.** An account can't start a second application, and a domain can be approved only once. During the demo, show the form and stop before **Submit for review**.

## Prep checklist

### A week before

- [ ] **Get Buckley's permission.** The application uses the school's name and logo and states that it uses WebCal. Have someone authorized by the school agree to it.
- [ ] **Confirm student email really ends in `@buckley.org`.** Compass accepts only the exact domain, so `@students.buckley.org` would not work.
- [ ] **Sort out site access.** <https://compass-lucas.lucasinus.chatgpt.site> is private to its owner behind ChatGPT sign-in. Every browser in the demo must pass that screen.
- [ ] **Confirm the hosted site is current.** After sign-in you should see **Academics / Community / Resources**. If you see Home / Guide / Courses, republish it. Check that the current Firestore rules and indexes are deployed too.
- [ ] **Get a platform reviewer account** to approve the application. See [school registration](school-registration.md).
- [ ] **Submit and approve Buckley** ([steps 2 and 3](#2-register-buckley)). Have ready:
  - a square logo (PNG, JPEG or WebP, up to 20 MB, ideally on a plain background)
  - a course catalogue PDF, up to 20 MB
- [ ] **Set up the accounts**, each with a working `@buckley.org` mailbox:
  - **Student A**, the presenter
  - **Student B**, the helper
  - **School administrator**, an address entered at approval
  - *Optional:* one unused mailbox, only for creating an account live

### The day before

As the **school administrator**:

- [ ] **Admin Login → The Buckley School → Post categories → Add category**. Add `Clubs`, `Events` and `Q&A`.
- [ ] In **Post review**, leave **Require approval for school posts** off so the live post appears at once.
- [ ] *Optional:* turn on **Allow school Google sign-in**. It is off by default, and the Google button is hidden until then.
- [ ] Join Buckley with this account, open **Resources**, select **+** (Add resource), and add two or three `https://` school links.

As **Student B**:

- [ ] **Community → Contact**: turn on **Show me in Contact**. Without this, Student A cannot find them.
- [ ] Publish two posts, one with **Priority** set to **Important**.
- [ ] Submit one photo album, then approve it as the administrator under **Post review → Photos**.

As **Student A**:

- [ ] Open **Community → Calendar** once and close the **Connect calendar** sheet. It opens by itself only the first time.
- [ ] Put an `.ics` file on the desktop: under 512 KB, no recurring events, nothing personal, with events in the demo month.
- [ ] Put one or two campus photos on the desktop (JPG, PNG or WebP, under 8 MB each). Use photos you may share.
- [ ] Rehearse once on the real site, including right-clicking a chat message.

### Ten minutes before

- [ ] **Browser 1 (shared screen):** signed out, on the Compass welcome page. Widen the window so navigation is on the left.
- [ ] **Browser 2 (separate profile or laptop):** Student B, on **Community**.
- [ ] *Optional* **Browser 3:** the administrator. Admin Login replaces whoever is signed in, so never use Browser 1 for it.
- [ ] Passwords in a password manager, off screen. Notifications silenced, mailboxes closed.
- [ ] Don't enroll anyone in Alderline or Cedarbrook. They are retired.

## Part 1: Spoken script

Read the quotes. **Do** points to the matching step in Part 2.

### Opening (45 seconds)

**Do:** stay on the welcome page ([step 1](#1-welcome)).

> "Hi, I'm ______, and this is Compass. Think about a new student's first week. The calendar is in one place, club news is in another, and you still don't know who to ask. Compass puts school life in one app. I built it, and today I'll show it as a student at The Buckley School."

### Register a school (60 seconds)

**Do:** open the form, scroll through it, go back ([step 2](#2-register-buckley)).

> "Every school starts with an application: the school's name, a contact, a logo and the course catalogue. Students will sign in with the same email domain as that school contact."

> "A person reviews each application before the school appears. Ours is already approved, so I won't submit it again."

### Join (60 seconds)

**Do:** choose Buckley, show First login, go back, log in ([step 4](#4-join-or-log-in)).

> "I pick Buckley, and notice I only type my username. The at-buckley-dot-org part is locked, so you need a Buckley address, and you have to verify it."

> "New students set a password, then add their name and grade. I already have an account, so I'll log in. Watch the logo."

*Pause for the animation.*

> "The Buckley logo becomes my chat button."

### Academics (30 seconds)

**Do:** point, don't click ([step 5](#5-academics)).

> "I land on My school day, which is built for assignments, attendance and classes. Buckley's classes aren't loaded, so it's empty today. Connecting real class data is a next step."

### Community (90 seconds)

**Do:** publish a post, then show First week ([step 6](#6-community)).

> "This is Community, just for our school. Important posts stay at the top. I'll add one about a study group."

*Publish the post.*

> "I set the priority, and I could hide my name from other students. For anyone new, First week gathers the things you need first."

### Campus photos (45 seconds)

**Do:** submit a photo, show its status ([step 7](#7-campus-photos)).

> "Campus photos is our shared album. When I submit a picture, it doesn't go straight up. It says Pending review until a school administrator approves it."

### Contact and chat (90 seconds)

**Do:** find Student B and chat ([step 8](#8-contact-and-chat)).

> "Now I'll find a classmate. You're only listed here if you choose to be. I select their name, and we're talking."

*Student B replies.*

> "That reply came from the other computer. I can react, reply, fix a typo, or undo a message I just sent. I'm also in a group for the whole school and one for my grade."

**With only one account:**

> "With a second student online I'd message them here. Meanwhile, here are my school and grade groups."

### Resources and calendar (60 seconds)

**Do:** show Resources, then import the calendar ([step 9](#9-resources-and-calendar)).

> "Resources is where the school keeps its important links. Administrators add these themselves."

> "And here's the calendar. I can connect a private link or import a file. I'll import one."

*Switch from Month to Week.*

### Safety (45 seconds)

**Do:** try the blocked post, show the report menu, switch to dark ([step 10](#10-safety-and-profile)).

> "Because this is for students, safety matters. Let me try posting a phone number."

*Wait for the message.*

> "Blocked before anyone sees it. If something does get through, you can report it or block the person."

> "And yes, there's dark mode."

### Closing (30 seconds)

> "So that's Compass: one place for a student's school day, community, conversations and resources. The hardest part for me was ______. Next, I want to ______. Thank you. What questions do you have?"

### Likely questions

| Question | Answer |
| --- | --- |
| Can other schools see our posts? | "No. Posts are shared within one school." |
| Are messages private? | "In Compass, only the two people can read a direct chat. It's stored in Firebase and isn't end-to-end encrypted." |
| Is anonymous really anonymous? | "Other students see 'Anonymous student'. The account is still recorded behind the scenes." |
| Is Buckley using this? | "This is a student project demo." Change this only if the school has agreed to more. |
| What did you build it with? | "Flutter for the app, and Firebase for accounts and data." |

## Part 2: Step-by-step walkthrough

**Bold** is an exact label. Icon-only buttons are named by their tooltip.

### 1. Welcome

1. Open <https://compass-lucas.lucasinus.chatgpt.site> in Browser 1. Finish ChatGPT sign-in if asked.
2. You should see the **Compass** logo, **Find Your School**, **Admin Login**, **Privacy policy** and **Support**.

If you land inside the app: **Profile → Settings → Log out**.

### 2. Register Buckley

> **During the demo:** do steps 1–3, scroll through the form, and select the back arrow. Submit only during prep.

1. Select **Find Your School**. The page is titled **Find your school**.
2. Scroll to "Contact your school admin to register your school." and select **Register**.
3. The **Register a school** page opens. Fill it in from top to bottom:

| Section | Field | Enter | Rule |
| --- | --- | --- | --- |
| School | **School name** | `The Buckley School` | 2–120 characters, or "Enter at least 2 characters." |
| School | **Our school uses WebCal for scheduling** | Check it, if the school confirmed it | Required, or "Confirm that your school uses WebCal." |
| Contact | **Your full name** | Applicant's name | 2–80 characters |
| Contact | **Your school email** | `name@buckley.org` | Must be valid, or "Enter a valid school email." |
| Contact | **Use a different school contact** | Leave unchecked | If checked, adds **School contact name** and **School contact email**. The contact's domain becomes the student domain. |
| Files | **School logo** | **Choose → Choose image** | Square, up to 20 MB, or "The logo must be square. Choose an image with equal width and height." |
| Files | **Course catalogue PDF** | **Choose** | PDF up to 20 MB |
| **Optional details** | **Your role at the school** | Applicant's role | Optional |
| **Optional details** | **City or region** | School's city | Optional |
| **Optional details** | **School color** | School's hex color | Six digits; default `#244A73`. Otherwise "Enter a six-digit color like #244A73." |

After a logo is chosen, its row reads "Transparent logo attached".

4. Select **Submit for review**.
5. If you aren't signed in, **Verify your email** opens with the address filled in. Enter **Choose a Compass password** (10–128 characters) and select **Send verification email**. If the address already has an account, select **I already have an account**.
6. Open the link in the email, return to this tab, and select **I verified my email**.
7. You should see **Application submitted** and "Your school will appear in Find your school after approval." Select **Done**.

The link **Check application status** on the form shows the result later.

### 3. Approve Buckley (prep only)

Use a separate browser and a platform reviewer account.

1. On the welcome page select **Admin Login** and sign in.
2. On **Administration**, select **School applications → Pending → The Buckley School**.
3. Check the domain is `@buckley.org`, WebCal is **Confirmed**, and the PDF is attached.
4. Under **School administrators**, check **Administrator email**. It starts as the school contact's address. You may add up to two more, all at `@buckley.org`.
5. Select **Approve school**. Reload **Find your school** to see Buckley.

Command-line fallback, for someone with Firebase Admin credentials, from the repository root after `npm --prefix functions ci`:

```sh
node functions/review-school.js compass-database-480ea APPLICATION_ID approve
```

### 4. Join or log in

**Show First login (safe to do live; nothing is created before Create account)**

1. **Find Your School**, then type `Buckley` in **Search schools**.
2. Select **The Buckley School**. The page is titled **Welcome Back**.
3. Select **First login** at the bottom.
4. Under **School email**, point out the fixed `@buckley.org`. Type the username only, and select **Continue**. A bad username shows "Enter your school email username."
5. Point out **Password** and **Confirm password**, then select the back arrow to return to **Welcome Back**.

**Log in (recommended)**

1. Enter Student A's username under **School email**, and the **Password**.
2. Select **Log in**. The school animation plays for about two seconds.

If this address registered the school but never joined, **Your real name** appears first. Enter the name and grade and select **Continue**.

**Create an account live (optional; needs an unused mailbox)**

1. Follow First login through the username, then set the password:
   - 10–128 characters, or "Use 10–128 characters."
   - both fields match, or "The passwords do not match."
2. Select **Continue**. On **Your real name**, enter **Full name** (2–60 characters) and **Grade** (9–12; starts on Grade 11). Compass can't change the grade later, so check it.
3. Select **Create account**. **Verify your school email** appears.
4. Open the emailed link off screen, return, and select **I verified my email**.

### 5. Academics

1. You land on **My school day**, showing **Assignments**, **Attendance** and **Classes**.
2. With no classes loaded, it reads "0 due today · 0 due tomorrow" and "Your classes will appear here."
3. Point at the three rows and move on.

### 6. Community

1. Select **Community**. Point out **Important** and **Regular posts**.
2. Select the pencil at the upper right (**Create a post**). **New post** opens.
3. Fill in:
   - **Category**: `Clubs` (shown only if the administrator added categories)
   - **Title** (up to 140 characters): `Study group this week`
   - **Message** (up to 5,000 characters): `Meeting in the library after school on Thursday. Everyone is welcome.`
   - **Priority**: **Important** (choices are Normal, Important, Urgent)
   - Point out **Post anonymously**, and leave it off
4. Select **Post**. The post appears under **Important**.
   - If the button reads **Submit for review**, approval is turned on and the post will wait.
   - An empty title or message shows "Enter a title and a message."
5. Point out the comment, heart and bookmark icons. The bookmark tooltip and the matching Profile tab are in Chinese (收藏, "saved").
6. Scroll down and expand **First week**. Point at the four links without opening them.

To show the post in Browser 2: select **Post options → Refresh posts**.

### 7. Campus photos

1. At the top of **Community**, select **Campus photos**. The seeded album is here.
2. Select **Post photos**.
3. Enter **Title** `A morning at Buckley` and a short **Caption**.
4. Select **Add photos (0/4)** and choose one photo. Wait for "Preparing photos…" to finish.
5. Select **Submit for review**. You should see "Photos submitted for review."
6. Expand **Your submissions**. The album reads **Pending review**.

With no photo: "Add at least one photo." Over 8 MB: "Choose photos smaller than 8 MB each."

*Optional, Browser 3:* **Admin Login → The Buckley School → Post review → Photos**, open the album, select **Approve**. In Browser 1 select **Refresh photos**.

### 8. Contact and chat

**Start the chat**

1. Go back to **Community** and select **Contact**.
2. Keep **Student** selected. Type Student B's name in **Search contacts**.
3. Point out **Show me in Contact** at the bottom.
4. Select Student B. The conversation opens right away.

**Send messages**

5. Type `Are you coming to the study group?` and press **Enter**.
6. Press **Shift+Enter** to show a new line without sending. Messages can be up to 4,000 characters.
7. Student B opens chat in Browser 2, selects Student A and replies `Yes, see you there!`
8. Right-click the reply (or press and hold). Pick a reaction, or point out **Reply**, **Copy** and **Report message**.
9. Right-click your own message and point out **Edit** (15 minutes) and **Undo Send** (2 minutes).

**Show the groups**

10. Go back until you see the round school-logo button at the lower right, and select it (**Open chat**).
11. Under **Messages**, point out **The Buckley School** and your **Grade** group.
12. Point out the pencil (**New chat**), which makes a group with up to seven other people.
13. Press **Esc** or select **Back to campus**.

**With only one account:** open **Contact**, point out the search and **Show me in Contact**, then do steps 10–13.

### 9. Resources and calendar

1. Select **Resources**. Point out the school links, marked with a diagonal arrow.
2. Select **School calendar**. If **Connect calendar** opens, skip to step 4.
3. Select **+ Connect**.
4. Point out **Private WebCal URL**. Don't paste a real link while sharing.
5. Select **Import an .ics file instead** and choose the file. You should see "Imported calendar" and the event count.
6. Switch **Month**, **Week**, **Day**. In **Month**, select a day with a dot, then an event for details.

Live links work for MySchoolApp, Google, Outlook and iCloud calendars. For others, import a file.

### 10. Safety and profile

**Blocked post**

1. Go to **Community → Create a post**.
2. **Title** `Study group`, **Message** `Text me at 310-555-0142`. The number is fictional.
3. Select **Post**. You should see:

   > That message can't be sent because it includes language or a phone number that isn't allowed.

4. Clear both fields and select **Close composer**. Compass saves drafts, so leftovers would reappear.

Use the phone number instead of bad language on a shared screen.

**Report menu**

5. On Student B's post, open **Post actions** and point out **Report post** and **Block person**.
6. Select **Report post**, show **Choose a reason**, then **Cancel**. **Send report** files a real report.

**Profile**

7. Select **Profile**. Point out **Edit profile**.
8. Select **Settings**. Under **Appearance**, select **Dark**.
9. Don't select **Delete account**.

### After the demo

- Delete the live post: **Post actions → Delete post**.
- Decline the pending album under **Post review → Photos → Reject**.
- **Profile → Settings → Log out** in every browser.

## If something goes wrong

| Problem | What to do |
| --- | --- |
| The site asks for ChatGPT sign-in or refuses you | Use the owner's browser |
| Buckley isn't in the list | It isn't approved, or the page is old. Reload. |
| "Student sign-in opens after your school is approved." | No school has been approved yet. Finish step 3. |
| No verification email | Check spam, wait a minute, select **Resend verification email**. Live, switch to a ready account. |
| "This email already has a Compass account." | Use **Log in** instead of **First login** |
| "Email or password is incorrect." | Retype it once, then use the other account |
| "No administrator access." | That address isn't an assigned administrator |
| Student B isn't in Contact | Student B turns on **Show me in Contact** |
| A new post isn't in Browser 2 | **Post options → Refresh posts** |
| "Saved on this device. Compass couldn't sync that change." | Check the connection and retry |
| Calendar import fails | Remove recurring events, or skip to safety |
| Everything fails | Give the Part 1 script over screenshots from rehearsal |
