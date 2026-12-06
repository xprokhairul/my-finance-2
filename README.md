# My Finance — Flutter starter app

A personal BDT salary, budget, expense and savings tracker.

## Included in this first version
- Offline SQLite transaction storage
- Main salary and part-time income plan (editable in Settings)
- Expense, income and savings entries
- Default monthly budgets: Family 4000, Food 5000, University 2500, Gym 1000, Personal 2000
- Edit/add budget categories
- PIN lock and device biometric unlock (set PIN in Settings)
- Dark theme dashboard and activity history

## Important accounting behaviour
The app stores actual income, expenses and savings separately:
- Balance = recorded income - recorded expenses - recorded savings.
- The ৳16,000 salary and ৳3,000 part-time amount are planning defaults only; they are NOT automatically added as received income.
- When part-time pay arrives, record it using **Add Savings** → **Part-time Savings** so it is treated as saved money. If you need total income reporting, record it as Income and then separately record the transfer to Savings; do not record the same amount twice.
- Budget allocations are plans, not expenses. Add an expense only when money is actually spent.

## Requirements
Flutter SDK 3.3+ and Android SDK. This project is source code; it is not a prebuilt APK.

## Build
1. Install Flutter and Android SDK on a computer, or use a cloud development environment.
2. Extract this folder.
3. Run `flutter pub get`
4. Run `flutter run` to test on an Android device.
5. Run `flutter build apk --release`
6. APK output: `build/app/outputs/flutter-apk/app-release.apk`

## Phone-only build route
A phone can edit/upload this source, but compiling Flutter APKs directly on an Android phone is not a reliable beginner workflow. A practical route is GitHub + GitHub Actions:
1. Create a GitHub repository and upload all project files.
2. GitHub Actions can build the APK in the cloud. Add a workflow based on the official Flutter action and download the build artifact.
3. For production signing and Play Store release, create and protect your own Android signing key.

## Cloud backup (next phase)
This starter is offline-first. Firebase cloud backup/sync is intentionally not active yet because it requires a Firebase project, Android app registration, configuration files, and secure per-user authentication. Do not upload financial data to a public database. Next phase should add Firebase Auth + Firestore/Storage rules and encrypted backup/restore.
