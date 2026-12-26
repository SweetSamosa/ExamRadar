# ExamRadar
A Flutter web pilot for Indian entrance and recruitment exams. No paid API or Firebase account is required. Profiles and bookmarks stay in local browser storage.

## Run
- **Windows preview ZIP** — extract everything, then double-click Start.cmd with Python 3.11 installed. Keep the console open while using the app. The app listens only on 127.0.0.1 port 8764. Close the console to stop it.
- **GitHub source checkout** — install a recent stable Flutter SDK and Python 3.11. Run the following commands from the repository root.

~~~sh
python -m pip install -r feed/requirements.txt
python feed/test_update.py
dart test/status_test.dart
dart test/exams_test.dart
dart test/groups_test.dart
python feed/update.py
flutter pub get
flutter run -d chrome
~~~

## Firebase data flow

The web client reads the public notices and boards documents in the default Firestore database of examradar-686ed. The [public app](https://examradar-686ed.web.app/) uses Firebase Hosting. To build a separate local copy, run `flutter build web` and serve build/web over HTTP. No cloud credential is required for readers. The preview's local server serves only the app, assets and fallback files. It never runs the collectors on a user's device.

The client checks the notice version every 15 minutes while running. It downloads the full snapshot only when the version changes. Boards are checked at startup and on manual refresh. If a request fails, the app uses its cached snapshot or packaged data. LIVE badges disappear after 12 hours without fresh data. Profiles and saved notices remain in browser storage. Reminders are calendar exports and must be reimported after a deadline change.

The [GitHub workflow](https://github.com/SweetSamosa/ExamRadar/actions/workflows/refresh.yml) runs on a three-hour schedule, manually and on changes to the feed scripts. It checks sources, tests the parsers and publishes via a short-lived GitHub OIDC identity limited to this repository's main refresh workflow. There is no service-account key in the app or repository. Only the two named public documents allow unauthenticated reads. Client writes and collection listing are denied. The custom publisher role is allowed to update existing documents in the default database. Keep this database dedicated to the public exam feed.

The project is on the Firebase free tier. Monitor [usage](https://console.firebase.google.com/project/examradar-686ed/firestore/usage) as traffic grows. The publisher rejects payloads over 950,000 bytes. If the feed approaches that size, partition it into smaller documents before raising coverage.

## Using the app

Home shows Curated for you and searches within the current profile. Students select one or more fields, or keep All fields. Existing profiles use All fields until edited. Home applies qualification, role, chosen fields and geography. Exams lets you change region while retaining role and qualification. Old bookmarks remain in browser storage while a different profile is selected.

Entrance exam discovery reads public indexes from Shiksha, Collegedunia and AglaSem. The reviewed programme list in feed/entrances.json maps known names to course levels, fields, regions and official portals. Unavailable or incomplete indexes can use reviewed snapshots. Check the boards map in the feed for source status. New names require review. Exam guides do not establish application dates or eligibility for a specific institution. The LIVE badge requires separate application evidence.

Cards show registration, exam date announcement, admit card release and result milestones. Green segments mark recorded updates. Missing evidence stays gray. Remind me downloads a calendar event with a display alarm. Import it on the device where you want the alert.

LIVE refers to applications, not the date of the written exam. Timing uses IST. If an exact cutoff is unavailable, the closing day displays Check closing time. Fees can be due before or after the application closes. Always confirm corrections, eligibility, fees and the actual application status on the official portal.

## Exam cards and following updates

Save a card to follow the exam on this browser. On startup, on manual refresh and every 15 minutes while the app is running, the client compares the latest feed with saved exams. New notices and changes to tracked dates appear as a badge on Saved. Opening the card marks its updates read. Device notifications are separate calendar imports. Saved exams stay local to this browser.

Each entrance guide has an identifier for the exam and programme. The app combines matching authority notices and application records with that guide. Separate UG and PG routes retain distinct identifiers. Recruitment notices are grouped when they share an exam cycle or an identifiable recruitment number. A record without a reliable match can remain separate. Raw feed rows are inputs, so feed row counts are higher than the number of cards.

The scheduled collector checks the authority pages in feed/entrances.json and the dedicated pages in feed/guide_updates.py. Reviewed documents and dates are stored in feed/guide_notes.json. The dated snapshot in feed/guide_snapshot.json covers intermittent outages. Saved copies of notices remain available for up to 60 days from their last sighting. Publication of a form, correction link or old result on a portal alone does not open registration. Always confirm exact dates in the linked document.

## Coverage and limitations

The collectors use the NTA archive, Bihar PSC, state PSC pages, central recruitment and entrance portals, district recruitment tables, and additional authority-specific parsers. Discovery sources are retained in the public feed for auditing. The interface displays only authority links and indicates unconfirmed reports. A reported date does not qualify for LIVE. Coverage varies when authorities publish through JavaScript, documents change, sites are unavailable, or dates require manual review. A portal in Boards does not guarantee a currently open application. A notice is not necessarily a separate exam. Similar notices from different sources can overlap.

### Railway, SSC, IBPS and Army

Search for Railway RRB, SSC, IBPS or Indian Army. Use All or Notices to see updates that lack confirmed application dates. Details shows official documents and portal links when available. A pending link means no recognised official destination was found. Website reports can describe the same exam or an older cycle. Their presence does not confirm that registration is open.

The scheduled collector uses Playwright with installed Google Chrome for the public SSC notice board and RRB Apply landing page. A local collector needs Chrome and the packages in feed/requirements.txt for those two sources. The preview needs neither Chrome nor Playwright to read Firebase. When the runner cannot read these official pages, feed/official_cache.json can supply manually checked SSC and IBPS notices for up to three days from the recorded check. These copies cannot trigger LIVE. SSC links open the board with a text fragment. Railway updates are skipped when the portal says no advertisement is live. IBPS recruitment pages are discovered from the home page. Publisher coverage includes Army recruiting news. Short Service Commission and Staff Selection Commission are separate, as are IBPS regional rural banks and Railway Recruitment Boards.

Reviewed opening dates come from specific official notices or reviewed application tables. Changed documents require review. The CUET PG and two Bihar PSC application profiles are also compared against publisher dates where available. Some application profiles can disappear during a source outage. Cached ordinary notices may remain for three days. New formats require a new parser and tests before the data can be treated as confirmed.

Final results close a cycle. The updater recognizes BPSC final-result filenames with a dated publication stamp and uses the advertisement number to connect related notices. For other formats add the confirmed cycle ID and ISO result date to feed/results.json. The client and updater hide the cycle at midnight IST 15 calendar days after that date, including bookmarks. Preliminary results do not trigger removal. The results map keeps removed cycles from reappearing. Review revised result dates manually.

The local ZIP includes vendored Python libraries, a compiled browser preview and third-party notices. The repository uses source files and dependency declarations.

## State and public sector recruitment

Job seekers can filter Exams by State PCS, Staff selection, Judiciary, State PSU and Central PSU. State PCS includes commission notices for other posts. Judiciary includes judicial service exams and court staff. A High Court serving several states appears under each jurisdiction. Always check which posts and jurisdictions the advertisement covers.

Home keeps notices with missing qualifications in a separate Check eligibility list. The directory can appear even if there are no matching applications. Only reviewed application windows can be LIVE. Some authorities publish dynamic pages or block automatic reading, so the directory is broader than the automated notice feed. The collector in feed/recruitment.py checks supported official pages for dated documents. The Gujarat OJAS dates and qualifications depend on the original PDF checksums. The app uses cached institutional marks from official websites in web/logos.json and a generic icon when one is unavailable.

## Profiles, sharing and opt-in Web Push

Names, six avatar choices and home states are browser-local. Home state and exam filters can differ. The share sheet renders PNGs locally and sends only public exam information after the user chooses an action. When no official link is known it links to ExamRadar and labels the link accordingly.

On HTTPS, alerts.js registers alerts-worker.js. The browser asks for permission only after the user switches on alerts. Firestore stores the push endpoint, the subscription public key, auth value and SHA-256 hashes of up to 250 recent saved identifiers. These hashes are pseudonymous, not anonymous. No profile name or home state is included. Profile → Saved exam alerts off removes the subscription. Clearing storage first can leave an unreachable registration.

The browser keeps a random 256-bit write capability for its subscription. Firestore rules deny all client reads of alerts and server/push. Public write endpoints can consume the free quota, so monitor Firestore usage. The GitHub refresh identity needs entity get, list and update on this database. Its scheduled feed refresh compares two snapshots by record ID and sends changes with pywebpush to supported endpoint hosts. Delivery depends on the browser and stable source IDs. Calendar reminders remain separate. For another deployment generate a fresh VAPID pair. Store its PEM private key only in the restricted server/push document, and put only the matching public key and Firebase project ID in web/push-config.json.
