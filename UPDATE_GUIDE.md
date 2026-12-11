# MoneySplitter Update and Release Guide

Follow this checklist for feature work, Firestore schema/rules changes, and Android releases. Read `AGENTS.md` first; its invariants apply throughout. Do not treat the latest known baseline (20/20 tests, 0 analyzer issues) as validation of a new change.

## 1. Before implementation

- [ ] Confirm the requested behavior and inspect the relevant code under `lib/models/`, `lib/services/`, `lib/providers/`, `lib/screens/`, `lib/widgets/`, and `test/`.
- [ ] Keep changes scoped; preserve Material 3 styling, Riverpod 3/Notifier state flow, and existing Firebase integration.
- [ ] For settlement or currency behavior, use `SettlementEngine` and integer paise. Preserve legacy rupee-based stored fields and behavior.
- [ ] If adding a model field, update serialization/deserialization consistently. New optional Firestore fields must use safe defaults in `fromMap`/`fromFirestore` so old documents remain readable.

## 2. Firestore schema or rules changes

- [ ] Identify whether the change affects Firestore document shape, reads, writes, or access control.
- [ ] Keep parsing backward-compatible; do not assume all stored documents have newly added fields.
- [ ] Review `firestore.rules` against the intended users, groups, invites, expenses, and settlements access paths. Never weaken access as a shortcut.
- [ ] Run applicable tests and `flutter analyze && flutter test`.
- [ ] When rules changed and deployment is intended, deploy explicitly to the configured project:

  ```powershell
  firebase deploy --only firestore:rules --project moneysplitter-754a0
  ```

- [ ] Verify the CLI result before reporting deployment. Do not claim a deployment if this command was not run successfully.

## 3. Validate feature changes

- [ ] Use the required Android environment before any Android build: `JAVA_HOME` must point to a JDK 21 installation directory, and `ANDROID_HOME` must be `C:\Android\Sdk`.
- [ ] Verify Java and Flutter/Android tooling (`java -version`, `flutter doctor -v`).
- [ ] From the workspace root, run:

  ```powershell
  flutter analyze && flutter test
  ```

- [ ] Resolve new analyzer issues and test failures. Report the actual result; do not substitute the recorded baseline for a fresh run.
- [ ] For UI or device-dependent behavior, install and exercise the build on Android as described below.

## 4. Prepare an Android release

- [ ] Confirm the release version in `pubspec.yaml`. Preserve the existing semantic version policy and increment the `+buildNumber` on every release (for example, `1.0.0+2` after `1.0.0+1`).
- [ ] Do not change `applicationId` from `com.example.money_splitter`; it currently matches the Firebase Android package registration. Changing it would require an intentional Firebase/app identity migration and is not part of routine release work.
- [ ] Confirm the intended Firebase project is `moneysplitter-754a0`.
- [ ] Check Android signing before distributing anything. **Current `android/app/build.gradle.kts` signs the release build type with the debug signing configuration.** Configure the intended release keystore securely before public release; the APK produced with debug signing is not production-release-ready.
- [ ] If setting up signing, use the organization's approved secure secret mechanism / private Gradle properties. Keep keystore files and passwords out of source control and logs. Preserve any established signing key; never overwrite or regenerate it. Verify the configured release signature before distribution.
- [ ] Ensure `JAVA_HOME` points to JDK 21 (the JDK directory, not an archive/executable) and set `ANDROID_HOME` to `C:\Android\Sdk`. For the current PowerShell session, for example:

  ```powershell
  $env:JAVA_HOME = 'C:\path\to\jdk-21'
  $env:ANDROID_HOME = 'C:\Android\Sdk'
  java -version
  flutter doctor -v
  ```

  Replace the example JDK path with the actual installed JDK 21 directory. These are required build settings, not claims about the shell's current environment.

## 5. Build and identify outputs

- [ ] Run the final checks: `flutter analyze && flutter test`.
- [ ] Build an Android APK:

  ```powershell
  flutter build apk --release
  ```

  Expected output: `build\app\outputs\flutter-apk\app-release.apk`. Gradle may also expose the APK at `build\app\outputs\apk\release\app-release.apk`.

- [ ] Or, for Google Play bundle distribution, build an AAB separately:

  ```powershell
  flutter build appbundle --release
  ```

  Expected output: `build\app\outputs\bundle\release\app-release.aab`.

- [ ] Confirm the expected output exists and inspect its timestamp/size and signing identity. No AAB should be reported unless that file exists.
- [ ] For an archived copy, use an unambiguous versioned filename such as `MoneySplitter-v1.0.0+2-release.apk` or `MoneySplitter-v1.0.0+2-release.aab`. Replace the version/build values with those actually used. Do not rename the build output as evidence of a build; retain or record the original output path and verify the copied file.
- [ ] Record the exact command, output path, version/build number, signing status, and test results. Never call a debug-signed artifact production-ready.

## 6. Install and test on Android

- [ ] Connect an authorized Android device with USB debugging enabled, or start an Android emulator. Confirm it appears in `flutter devices`.
- [ ] Install the APK, for example:

  ```powershell
  flutter install --release
  ```

  Alternatively install the exact APK with `adb install -r "build\app\outputs\flutter-apk\app-release.apk"`.

- [ ] Launch the app and smoke-test Google Sign-In, group loading/creation, invite-link handling (`moneysplitter://join?token=...`), expense add/edit/delete, and settlement balances as relevant to the change.
- [ ] Check device logs for crashes and verify the UI and Firebase operations on the target device.
- [ ] For a release distributed through Play Console, upload and test the AAB through the appropriate internal testing track; an AAB is not directly installed with `adb install`.
- [ ] Report device/emulator, build artifact, checks performed, and any remaining signing or release caveats.

## Known workspace release state

- Current app version: `1.0.0+1`.
- Latest known test/analyzer baseline: 20/20 tests passed; 0 analyzer issues (not necessarily rerun for a later change).
- Release APKs were present at `build\app\outputs\flutter-apk\app-release.apk` and `build\app\outputs\apk\release\app-release.apk` during the latest workspace inspection. No `.aab` was present.
- Current Gradle release signing uses the debug signing configuration. The APK's existence does not establish a production-ready release.
