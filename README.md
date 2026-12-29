# Nsimbi Impact (Flutter)

The Flutter app for Android and iOS, backed by the PHP/MySQL system in
`nsimbi-loans`. It replaces the native Android app (`nsimbi-android`): it
uses the same application ID (`nsimbiimpact.com`), so Play Store delivers it
as an update to that app. Its versionCode must stay above 16, the native
app's last release (the Gradle build checks this), and the release must be
signed with the key Play expects for the `nsimbiimpact.com` listing. The two
apps can no longer be installed side by side on one phone.

## Who gets what

The server sends each account's `audience` at sign-in (`login`, `whoami`):

| Role | Audience | In the app |
|---|---|---|
| 2 loan officer | staff | Log a trip, weekly outreach plan, my trips |
| 3 client, 4 staff borrower | client | Loan summary and history, apply for a loan, accept or decline an offer, pay with a slip photo, books, credit score and documents |
| 5 startup | startup | Loans with balance and payments, pay with a slip photo, apply (standard, LPO or asset financing, with document photos), contact details |
| 7 ESO | eso | Its own startups (no loan information), register a new startup with documents |
| 1 admin, 6 accountant | back_office | Back office (1.8): review loans (admins), pay out loans and top-ups, payment slips, payouts to check. Everything else on the website |

All access rules are enforced by the server; the app only hides screens a user
cannot use. See `nsimbi-loans/docs/mobile-api-outreach.md` for the API.

## Field use and offline trips

- A trip is written to the phone first, then sent. It is removed from the
  phone only after the server confirms it.
- Each trip has a random `client_key`, reused on every retry, so the server
  never stores a trip twice.
- Trips that could not be sent are labelled **Pending sync** and are sent on
  app start, on return to the app, after pull-to-refresh, or with **Send now**.
- Trips the server refuses are labelled **Needs fixing** and can be fixed or
  removed under My trips.
- Pending trips belong to the officer who logged them and are only sent while
  that officer is signed in.
- Weekly plans need a connection.

## My clients (officers)

A read-only list of the clients and startups assigned to the officer, with
each one's current loan: overdue first (most days first), then by due date.
It shows the name, business, place and phone, and can be filtered to those
owing or overdue, or searched. Clients the officer reaches only through extra
category or district grants on the website are not listed. From a client the
officer can open the phone's dialer with the number filled in (Android; the
app never calls by itself), or log a trip with the client and place filled in.
Needs a connection.

## Starting the app

As in the existing Android app: a splash with the logo while the saved
sign-in is checked (at least 1.2 seconds), the welcome picture with
**GET STARTED** on the first run only, then sign-in. A member who signs in
sees the welcome screen ("What you can do", **Click Here**) before the home;
opening the app with a saved sign-in goes straight to the home. The old
app's "no internet" stop on the splash is left out: officers work offline.

## Back and Log out

The phone's back button goes back one screen, then from a client tab to Home.
On the first screen it asks for a second press before closing the app. The app
tells Android it always handles Back (`MainActivity.kt`, `lib/app.dart`);
without that, newer Android versions close the app. Log out is in the fixed
top bar of every home screen and client tab, and always asks first.

## Voice guide

A speaker button turns on spoken help (off until tapped; remembered on the
phone). It is in the top bar of every screen (the green button on sign-in).
When on, each screen says what it is for as it opens, each client tab when it
is chosen, and the sign-in, sign-up, loan and payment fields as they are
tapped. Turning it on shows a reminder about the media volume, or how to
install a voice when the phone cannot speak. A new screen needs a
`SpeakerButton(intro: ...)` and a line in `prompts.dart`; a test checks this.

The phone's own text-to-speech reads the text aloud (`flutter_tts`),
preferring a voice already on the phone, then one that works offline, then a
woman's (`pickVoice` in `lib/audio/voice_guide.dart`). What each prompt says is
in `lib/audio/prompts.dart`, in English, and is translated through
`docs/translations.csv` like the rest of the app. The voice follows the app's
language, and the open screen is read again when the language is changed:

- **Luganda and Kiswahili:** a woman's recordings, made with Sunbird AI's text
  to speech by `python tool/record_voice.py` (how to run it is at the top of
  that file). They are found by the translated words, so after changing a
  translation run the tool again; until then the phone reads the new words.
- **No recording, Kiswahili:** the phone's Swahili voice. Android downloads it
  the first time it is asked for (needs internet once); then English.
- **No recording, Luganda:** the old app's recordings for the sign-in and
  sign-up fields (`lib/audio/luganda_clips.dart`), else the Luganda text read
  by the Swahili voice, as phones have no Luganda one.

## Sign up (new members)

**Sign Up** on the sign-in screen opens the data consent, as in the existing
app, then three steps: personal details; business, income, next of kin and
NIN; photos (selfie with the front camera, ID front and back, two business
photos, optional trading licence) and a password. Each step is checked
before the next opens, with the server's rules: the choices, districts and
password minimum (8) come from `register_options`; the NIN must be 14
letters and numbers; members must be 18 to 100. Photos are scaled to
1200 px. Nothing is sent until **Submit Now** (`add_client`, no sign-in), and
the account exists only when the server says so; then the sign-in box holds
the new username. A refusal opens the step with the field. If the
connection drops while sending, the app says the account may have been
created and to try signing in first. Needs the backend from `nsimbi-loans`
branch `register-checks`.

## Client features

The screens follow the existing Android app's design (blue header with the
loan card, green buttons, five tabs: **Home, Loans, Books, Help, Profile**).
Shared pieces are in `lib/ui/brand.dart`; colours and button, field and card
styles are in `lib/theme.dart`, taken from the old app's `styles.xml`.

- **Home:** the current loan in a card (balance, offer, application or none),
  Apply for a loan (if the member can't apply now, it says why), Speak to
  record (opens Books and starts listening), the next repayment with Pay Now,
  and tiles for Credit Score and My loan. A new offer pops up once per visit.
  Log out asks first.
- **Loans:** totals (all, cleared, outstanding), a card per loan with status,
  progress and Pay Now on the owing loan, and a details screen. A pending
  application shows "Pending approval", not a balance.
- **Staff members (role 4):** apply for a salary loan or a business loan, one of
  each at a time, with the website's rules and limits. The business details and
  where to send the money are part of the form, and there is no offer step.
  With both loans open, home leads to Loans, where each is paid.
- **My loan:** loan status, outstanding amount, loan limit, repayment dates
  and how to get a bigger loan.
- **Help:** Nsimbi's phone numbers open the dialler (copied when the phone
  can't dial); the email and address can be copied.
- **Profile:** personal, business, banking, next of kin and loan summary,
  read-only; **Edit** opens My details below.

All of these use the same `api.php` actions as the existing Android app, and
need a connection. Nothing is shown as done until the server confirms it.

- **Apply:** choose a loan product (`get_loan_terms`) and an amount; the app
  checks the product's minimum and maximum, then sends `request_loan`. Staff
  answer with an offer.
- **Offer:** what the client receives after the fee, what they repay and how;
  accept or decline after a confirmation (`respond_loan_offer`).
- **Pay:** amount, method, optional transaction ID and a required slip photo
  (`pay_loan`). The payment waits for a loan officer to check the slip; the
  balance does not change until then, and the home screen shows the amount
  waiting. If the connection drops while sending, the app says the payment may
  have arrived and to refresh before sending again.
- **Books:** type what was sold, bought or spent; the server reads it into
  lines (`parse_book_input`) that the client checks and fixes before saving
  (`confirm_book_entries`) or discards. Today / week / month totals, recent
  entries with delete, and week or month reports. The client picks English,
  Luganda or Swahili; on Android a microphone button opens the phone's own
  speech screen (as the existing app does, no extra package and no
  microphone permission) and puts the words in the box to check before they
  are read. Luganda speech depends on the phone; the app suggests English or
  typing when nothing is heard. iOS has typing only for now.
- **My details:** clients change their phone, email, district, location and
  next of kin (`update_client_contact`). Name, NIN and business details are
  shown but kept by the office, because the loan limit is worked out from
  them. This action needs the backend from `nsimbi-loans` main deployed.
- **Credit:** score, loan limit, and photo uploads of a mobile money
  statement, utility bill or business records (`upload_credit_evidence`).
  PDFs are uploaded on the website.

Photos are scaled to at most 2000 px and sent as base64 in the JSON body.

## Startups and ESOs

Startups (`startup_*` actions) see only their own loans, the way the startup
portal on the website does: balance, what is paid and what is waiting for
review, and every repayment with its review status. They pay with a slip photo
(saved as waiting for review, like members), apply as on the website's new
application page (one open application at a time, only once the team has
approved the startup), and change their phone, email, location and district.
Offers are made by the team directly, so there is no offer screen.

ESOs (`eso_*` actions) see the startups linked to their organisation with
founder contact, place and approval status, and **no loan or repayment
information**: the startups have not agreed to share it. They register a
startup with the website's full form (NIN, TIN, bank details, the founder's
username and password, and document photos); it waits for the team's
approval, and the founder signs in after that.

## Change password

Every account (including back-office) can change its own password from the
lock button in the top bar (`change_password`). The current password is
required; the new one needs at least 8 characters. After 5 wrong current
passwords the server refuses for 15 minutes. The person stays signed in.

## Languages

The app can be shown in English, Luganda or Kiswahili. The language button is on
the sign-in screen and on each home screen, and the choice is kept on the phone.
Phrases not yet translated show in English. All phrases and their translations
are in `docs/translations.csv`; see `docs/translations.md` for translators and
for adding phrases. No extra package is used.

## Packages

Three packages were added, all approved:
- `flutter_secure_storage`: keeps the sign-in token in the Android Keystore or
  iOS Keychain.
- `path_provider`: finds the app's folder for the pending-trips file.
- `image_picker`: takes or chooses photos of payment slips and documents.
  iOS asks with the texts in `ios/Runner/Info.plist`.

HTTP uses Dart's built-in `HttpClient`.

## Run

```
flutter run                                                    # production API
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8098/   # local backend from the Android emulator
```

Android release builds only allow HTTPS. For a plain-HTTP local backend, use a
debug build.

## Tests

```
flutter analyze
flutter test        # unit and widget tests (fake backend)
```

Contract tests run the app's real API code against a running backend that
holds the fixtures from `nsimbi-loans/tests/outreach_api_test.php`,
`tests/startup_eso_api_test.php` and `tests/change_password_test.php` (run
them first):

```
flutter test test/backend_contract_test.dart --dart-define=BACKEND_URL=http://127.0.0.1:8098/api.php
```

`test/client_contract_test.dart` does the same for the client features and
also needs a `MYSQL` command line for the throwaway database; see the top of
that file.

## Not done yet

- iOS has not been built or run. That needs a Mac with Xcode (`flutter build
  ios`). Set the bundle ID and signing team in Xcode first.
- Most Luganda and Kiswahili phrases wait for a translator (32 of 510 are
  done, reused from the existing app). See `docs/translations.md`.
- Voice entry on iOS (needs Apple's Speech framework and a Mac).
- The iOS app icon is still Flutter's default (the Android icon is the Nsimbi
  icon from the existing app). iOS needs a 1024 px square source image.
