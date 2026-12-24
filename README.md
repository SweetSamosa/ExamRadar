# ExamRadar
A Flutter web pilot for Indian entrance and recruitment exams. No paid API or Firebase account is required. Profiles and bookmarks stay in local browser storage.

## Run
- **Windows preview ZIP** — extract everything, then double-click Start.cmd with Python 3.11 installed. Keep the console open for three-hourly refreshes. The app listens only on 127.0.0.1 port 8764. Close the console to stop it.
- **GitHub source checkout** — install a recent stable Flutter SDK and Python 3.11. Run the following commands from the repository root.

~~~sh
python -m pip install -r feed/requirements.txt
python feed/test_update.py
dart test/status_test.dart
python feed/update.py
flutter pub get
flutter run -d chrome
~~~

To build static files run `flutter build web`. Serve build/web over HTTP. The client checks feed.json every 15 minutes. The GitHub Actions job refreshes web/feed.json every three hours and supports manual runs. A hosted copy must receive the refreshed feed separately. There is no billing account, server deployment or cloud user database.

## Use
Choose Student or Job seeker, highest completed level, and central, state or both. State mode offers all states and union territories. Open Boards to search 262 public-facing portals by name, jurisdiction or type. For you matches education level and region. Subject, age, experience and reservation rules still require reading the official notice. Live shows reviewed regular application windows that are currently open. Notices includes other announcements. Home searches all records. Tap the bookmark to add a card to Saved.

Choose a date in a notice to download a calendar event. Import the file and enable calendar alerts. Replace the event if dates change. A saved record that leaves the rolling feed can retain older information. Always check the official PDF before acting.

## Coverage and the LIVE badge
The directory spans every state and union territory plus central authorities. It includes public service commissions, recruitment agencies, entrance exams, railways, school boards and professional bodies. The public service links follow the [UPSC directory](https://cms.upsc.gov.in/state-public-service-commissions/). The list also includes exam and recruiting portals. Individual links may change, and the directory is not a complete register of every examining body.

The scheduled importer checks NTA, Bihar PSC, the remaining 28 public service commission landing pages, IBPS and CBSE recruitment. The extra collectors look for up to six matching public PDF notices per page. Some portals require JavaScript, are temporarily unavailable or publish notices in a different format. See the boards field of web/feed.json for the latest outcomes. A link by itself cannot establish application status.

LIVE means the application window is open in IST. The app rechecks once a minute, excludes stale and disputed dates, and removes the badge at the exact cutoff. On a closing day without a published cutoff time, the notice says Check closing time. Always confirm fees and extensions with the authority before applying.

## Data quality
The Python updater reads up to 24 links from each of the [NTA archive](https://nta.ac.in/NoticeBoardArchive) and [Bihar PSC](https://bpsc.bihar.gov.in/) listings. Organiser marks come from [NTA](https://nta.ac.in/img/NTA_logo.png) and [BPSC](https://bpsc.bihar.gov.in/wp-content/uploads/2025/01/cropped-QT3Rx6On_400x400.png). They identify the source. This project is independent.

Four reviewed application profiles are supported. The CBSE deputation notice uses its official application dates on page 1 and is for serving officers. The other three profiles use a second-source comparison. CUET PG 2027 uses page 1 of the NTA PDF. The BPSC 16/2026 and 27/2026 scans use reviewed data from pages 1 and 6 or 1 and 4 respectively. Any altered official file requires review. For those three profiles the updater checks the opening, ordinary closing and payment dates against the linked [Sarkari Result](https://www.sarkariresult.com/) listings. Matching dates do not guarantee independent reporting. A mismatch suppresses open status. Secondary downtime leaves an official-only label. New notices appear automatically, while new application profiles need a reviewed entry in feed/catalog.py. The app suppresses open status after 12 hours without a fresh feed.

Final results close a cycle. The updater recognizes BPSC final-result filenames with a dated publication stamp and uses the advertisement number to connect related notices. For other formats add the confirmed cycle ID and ISO result date to feed/results.json. The client and updater hide the cycle at midnight IST 15 calendar days after that date, including bookmarks. Preliminary results do not trigger removal. The results map keeps removed cycles from reappearing. Review revised result dates manually.

The local ZIP includes vendored Python libraries, a compiled browser preview and third-party notices. The repository uses source files and dependency declarations.
