# Android setup notes

Create the Android wrapper from Flutter tooling (`flutter create .`) after extracting the project, then ensure the following permissions/features are available.

For `local_auth`, add to `android/app/src/main/AndroidManifest.xml` inside `<manifest>`:
```xml
<uses-permission android:name="android.permission.USE_BIOMETRIC"/>
<uses-permission android:name="android.permission.USE_FINGERPRINT"/>
```
Set the Android minimum SDK to at least 23 in the app Gradle configuration.

The app currently uses local SQLite storage. Fingerprint unlock is offered only after a PIN has been set in Settings and the device has biometric authentication enrolled.
