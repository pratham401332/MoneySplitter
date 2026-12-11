# MoneySplitter Agent Context

Read this file and `UPDATE_GUIDE.md` before making project changes. Keep this context and runbook current when a requested change alters these facts. Do not edit unrelated files or infer that a build, test, deployment, or release step happened without checking its evidence.

## Project snapshot

- Flutter app using Material 3, Space Grotesk, and a light theme (`#F97316` orange, `#0F172A` charcoal).
- State management: Riverpod 3 (`flutter_riverpod`), using the existing `Notifier` pattern (including `lib/providers/group_provider.dart`).
- Authentication: Firebase Auth with Google Sign-In. Backend data: Cloud Firestore.
- Firebase project: `moneysplitter-754a0` (also the configured default Firebase project).
- Deep links use `app_links`: `moneysplitter://join?token=...`.
- Currency is INR (`₹`). `SettlementEngine` performs calculations using integer paise.
- Current Android application ID and namespace are `com.example.money_splitter`. The Firebase Android client configuration uses the same package ID.
- Current `pubspec.yaml` version is `1.0.0+1`. Increment the `+buildNumber` for every release.

## Repository map

- `lib/models/` — app and Firestore data models.
- `lib/services/` — Firebase and other service integrations, including `firestore_group_service.dart`.
- `lib/providers/` — Riverpod state and application data flow.
- `lib/screens/` — app screens, including `SettlementScreen`.
- `lib/widgets/` — reusable UI.
- `firestore.rules` — Firestore authorization rules.
- `test/` — automated Flutter tests.
- `android/` — Android Gradle configuration and platform resources.

## Existing behavior and latest known baseline

- Google Sign-In and `AuthGate` are wired in `lib/main.dart`.
- Firestore rules cover users, invites, groups, expenses, and settlements; the known deployed project is `moneysplitter-754a0`.
- The app supports real-time group creation, the Your Groups hub, invite-token/link joining, and shared expense add/edit/delete.
- Settlement and group summaries calculate balances from provider state, including live group members and expenses.
- Latest known validation baseline: **20/20 tests passed and 0 analyzer issues**. This is a recorded baseline, not a claim that validation was rerun for the current change. For code changes, run `flutter analyze && flutter test`.
- Release artifact inspection found `build/app/outputs/flutter-apk/app-release.apk` and `build/app/outputs/apk/release/app-release.apk`. No `.aab` was found. The Android release build type currently uses the **debug signing configuration**, so the APK exists but is **not production-release-ready**.

## Non-negotiable change invariants

- Preserve the existing Riverpod architecture, theme, and integer-paise calculations in `SettlementEngine`.
- Keep Firestore `fromMap`/`fromFirestore` parsing backward-compatible. New optional fields must have safe defaults so older stored documents still deserialize.
- Preserve compatibility with legacy rupee-based expense and settlement fields while using integer paise for new calculations and storage.
- Never change the Android `applicationId` from `com.example.money_splitter` or change an established release signing key. Confirm the permanent ID before any first public release. The current Firebase Android package matches the current application ID.
- Never commit, print, or otherwise expose keystore passwords, private keys, or signing secrets. Do not overwrite or regenerate an existing release keystore.
- Bump the `+buildNumber` in `pubspec.yaml` for every release.
- If `firestore.rules` changes, review the access implications and deploy the rules to `moneysplitter-754a0` using `firebase deploy --only firestore:rules --project moneysplitter-754a0`; do not claim deployment unless confirmed.

## Build environment and release readiness

- Android builds require `JAVA_HOME` to point to a JDK 21 **installation directory** (not a downloaded archive or executable) and `ANDROID_HOME=C:\Android\Sdk`. Verify `java -version`, `flutter doctor -v`, and the Android SDK setup before building.
- Run `flutter analyze && flutter test` after code changes.
- Build an APK with `flutter build apk --release`; expected Flutter output: `build\app\outputs\flutter-apk\app-release.apk` (Gradle may also expose it at `build\app\outputs\apk\release\app-release.apk`).
- A bundle is a separate build: `flutter build appbundle --release`; expected output: `build\app\outputs\bundle\release\app-release.aab`.
- Current Android release signing is debug signing. Before public distribution, configure the intended release keystore securely and verify the resulting signature. Do not label a debug-signed APK production-ready.
- See `UPDATE_GUIDE.md` for the step-by-step feature, schema, rules, validation, build, and Android install checklist.
