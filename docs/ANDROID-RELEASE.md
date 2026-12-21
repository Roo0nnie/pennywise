# Releasing Penny Wise for Android

Package name: `com.ronnie.pennywise`. This is permanent once the app is on Google Play.

## Build a release

1. Raise `version:` in `apps/mobile/pubspec.yaml`. The number after `+` is the version code. It must be higher than every build already uploaded to Play.
2. Merge, then tag the commit and push the tag:

   ```bash
   git tag pw-v1.0.0
   git push origin pw-v1.0.0
   ```

   The workflow `.github/workflows/pennywise-android-release.yml` stops if the tag does not match the pubspec version. It runs the tests, then builds a signed App Bundle (`.aab`) for Play and a signed APK for testing. Both are kept as workflow artifacts for 30 days. The debug symbols are kept for 90 days, so keep them: they decode crash traces from that exact build.
3. Upload the `.aab` in Play Console yourself. The workflow never uploads anything.

The release build has `minSdk 26` (Android 8.0). The target SDK comes from the Flutter version in use and must meet Play's current requirement. Check it before each release.

## The signing key

Play App Signing holds the key that signs what users install. You sign uploads with an **upload key**. Turn on Play App Signing when you create the app in Play Console.

Create the upload key once, on your own computer:

```bash
keytool -genkeypair -v -keystore upload.jks -alias upload \
  -keyalg RSA -keysize 4096 -validity 10000
```

**Store `upload.jks` and its two passwords in a password manager, and keep a second copy on an offline drive.** Never put them in the repository, in chat, or in an email.

If you lose the upload key, Play support can reset it, but only after you prove you own the developer account, and updates are blocked until then. If you ever publish without Play App Signing, losing the key means you can never update the app again.

### GitHub secrets for the workflow

In the repository settings, add these secrets:

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | `base64 -w0 upload.jks` |
| `ANDROID_KEYSTORE_PASSWORD` | the keystore password |
| `ANDROID_KEY_ALIAS` | `upload` |
| `ANDROID_KEY_PASSWORD` | the key password |

### Building on your own computer

Copy `apps/mobile/android/key.properties.example` to `apps/mobile/android/key.properties` (git ignores it), fill it in, and run:

```bash
cd apps/mobile
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols
```

Without signing material the release build fails on purpose instead of producing a debug-signed file.

## Before every release

- `flutter test test/pw` passes. It includes the privacy checks: no INTERNET permission, no backup, no data-collecting packages, no copyleft licences, no printing.
- Check the merged release manifest has no INTERNET permission:
  `cd apps/mobile/android && ./gradlew :app:processReleaseMainManifest`, then read
  `apps/mobile/build/app/intermediates/merged_manifest/release/processReleaseMainManifest/AndroidManifest.xml`.
- Scan the dependencies for known security problems (for example with
  [osv-scanner](https://github.com/google/osv-scanner) on `apps/mobile/pubspec.lock`). This is not yet automated.
- Install the APK on a real phone and run the checklist in the test plan.

## Battery saving can delay background work

Recurring transactions are also created by a daily background job. Android and phone makers may delay or skip it for apps in battery-saving modes. The app also creates anything due when it is opened, and again on every launch, so nothing is lost, only late.
