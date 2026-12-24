# YR Share emulator runs

Runs the YR Share Android APK on a clean Android emulator and records what it does.

The APK here (`app/YRShare.apk`) is the same build that is handed out publicly at
https://yrshare-download.vercel.app, so nothing private is stored in this repository.
It is here only because GitHub-hosted runners cannot download from a private repo
without a paid plan.

Run it from the Actions tab (workflow `yrshare-emulator`) or with the API. Each run
uploads `yrtest-out`: screenshots of every step, uiautomator dumps of each screen,
the device model and Android version, logcat, and the app's own files directory.

`test/drive.sh` drives the device: install, permissions, main screen, receive screen,
app list, language toggle, then the app's built-in self test (five file types, then
the 500 MB transfer). `test/ui.py` is a small uiautomator helper.
