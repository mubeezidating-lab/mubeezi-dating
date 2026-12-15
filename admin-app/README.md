# MUBEEZI ADIMN Android app

- Android application ID: `com.mubeezi.admin`
- Display name: `MUBEEZI ADIMN`
- Initial target: Android 11 and newer-compatible WebView.
- Framework: Capacitor 7 with a plain HTML/CSS dashboard.
- Existing administration pages remain hosted on Mubeezi Dating and use the existing Supabase project.

## Build

The GitHub Actions workflow `.github/workflows/build-admin-apk.yml` builds a debug APK when manually started or when files in `admin-app/` change.

After a successful workflow, download the `MUBEEZI-ADIMN-APK` artifact from the workflow run. The APK is intended for private testing and sideloading. A separately signed release APK should be prepared before public distribution.

## Important

The dashboard links to the live website, so an internet connection is required. The existing admin and statistics pages must remain deployed and accessible. The administrator login and server-side authorization must be secured before installing this app for production use.
