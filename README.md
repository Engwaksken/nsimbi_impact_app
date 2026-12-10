# Nsimbi Impact (Flutter)

The Flutter app for Android and iOS, backed by the PHP/MySQL system in
`nsimbi-loans`. It is built alongside the existing native Android app
(`nsimbi-android`), which stays in use until this app is accepted. The two
have different application IDs (`nsimbiimpact.com` and
`com.nsimbi.nsimbi_impact`) so both can be installed on one phone for testing.

## Who gets what

The server sends each account's `audience` at sign-in (`login`, `whoami`):

| Role | Audience | In the app |
|---|---|---|
| 2 loan officer | staff | Log a trip, weekly outreach plan, my trips |
| 3 client, 4 staff borrower | client | Own profile summary, current loan, loan history (read-only) |
| 5 startup, 7 ESO | startup / eso | Information screen pointing to the website (features to be agreed) |
| 1 admin, 6 accountant | back_office | Information screen: use the website (Finance → Travel Logs) |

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

## Packages

Only two packages were added, both approved:
- `flutter_secure_storage`: keeps the sign-in token in the Android Keystore or
  iOS Keychain.
- `path_provider`: finds the app's folder for the pending-trips file.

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
holds the fixtures from `nsimbi-loans/tests/outreach_api_test.php`:

```
flutter test test/backend_contract_test.dart --dart-define=BACKEND_URL=http://127.0.0.1:8098/api.php
```

## Not done yet

- iOS has not been built or run. That needs a Mac with Xcode (`flutter build
  ios`). Set the bundle ID and signing team in Xcode first.
- English only. The existing app also has Luganda and Swahili, and its
  translations and voice prompts need to be carried over.
- The client screens are read-only. Applying, paying and bookkeeping are still
  in the existing Android app.
- Startup and ESO features wait for agreement on what each may do and see.
- The launcher icon is still Flutter's default.
