# Translating the app (Luganda and Kiswahili)

Every phrase the app shows is listed in **translations.csv** in this folder.
It has one row per phrase.

| Column | What it is |
|---|---|
| english | The phrase as the app shows it. Do not change it. |
| luganda | The Luganda translation. Fill it in. |
| swahili | The Kiswahili translation. Fill it in. |
| source | Where an existing translation came from. "android app" means it was copied from the current Nsimbi Android app, where the English was the same. |
| used_in | Which screen files use the phrase, to help with context. |

A phrase left empty shows in English, so the app can be released with only
part of the list translated.

## Rules for translators

- **Keep anything in `{curly brackets}` exactly as it is.** The app puts a
  value there, for example `Balance {amount}` becomes "Balance UGX 120,000".
  Move it to wherever it belongs in your sentence, but don't translate or
  remove it. A translation that changes them is skipped and stays English.
- Phrases in CAPITALS are section headings; they are shown in capitals in
  every language, so write them in normal case if you like.
- "e.g." phrases are examples shown greyed out inside a box.
- Keep translations short: most are button labels or headings on a phone
  screen.
- The CSV can be opened in Excel or Google Sheets. Save it back as
  **CSV UTF-8** so letters such as ŋ and ’ are kept.

## Drafts to check

Every phrase now has a Luganda and a Kiswahili translation, but most were
drafted by Claude (an AI) and say "draft by Claude" in the **source** column.
A fluent speaker should check them. Start with what people agree to or pay:

1. The consent text on sign-up ("I agree to provide my personal information").
2. Loan offers: fees, interest, late charges, "You will receive ... and repay ...".
3. Paying a loan, and the messages after sending a payment or application.

When a phrase has been checked, write "checked" and your initials in the
source column in place of the draft note.

## Copied from the Android app: please check

32 phrases were copied from the Android app. Two of the Kiswahili ones may not
mean the same thing here:

- **Credit score**: "Historia ya Mikopo" means "loan history".
- **NEXT OF KIN**: "Wapendwa" means "loved ones".

## What stays in English

- Dates (for example "Mon 7 Dec") and month names.
- Names of loan products, and lists the server sends (such as document types).
  These come from the office's system.
- Phone system texts, such as the camera, photo picker and date picker.
- Error messages written by the server.

## For developers

After changing the CSV, or after adding a phrase in the code with `t('...')`, run:

```
dart run tool/translations.dart
```

This adds new phrases to the CSV, drops ones no longer used, keeps every
translation already there, and rewrites `lib/l10n/lg.dart` and
`lib/l10n/sw.dart`. It reports any translation whose `{placeholders}` don't
match the English, and exits with an error if there are any.

Write a whole sentence as one phrase with placeholders, e.g.
`t('Balance {amount}', {'amount': ugx(balance)})`. Don't build a sentence
from pieces, because word order differs between languages.
