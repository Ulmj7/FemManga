# Novelle on your local Wi-Fi

Novelle Admin and the reader are in the same Android app. The LAN APK points at
`http://172.16.151.72:8765/api`. The local FastAPI service stores accounts,
titles, chapters, and image references in SQLite. Its database and media live in
`server/data/` on this computer. Both the catalog and Admin use that library.

## Install and use the APK

Install `build/app/outputs/flutter-apk/app-staging-debug.apk` on Android and
connect the phone to the same Wi-Fi as the computer. With USB debugging
enabled and the device authorized, you can also install it from the repository.

```bash
adb devices -l
adb install -r build/app/outputs/flutter-apk/app-staging-debug.apk
```

- Sign in with the provisioned administrator account to open **Novelle Admin**.
- To put a manhwa in the library, tap **Upload chapter**, enter a series title
  and chapter number, and select its JPEG, PNG, or WebP page images from the
  phone's photo picker. Tap **Publish**. The first chapter creates the series.
  To add to an existing series, enter the same title. Number the page filenames
  in reading order. A chapter number can only be published once per series.
- Tap a series in Admin to change its **Introduction** or use **Choose cover**.
  Tap **Save** to publish those edits. Novelle uses the updated cover on Home and
  in Catalog. Reopen the series page to read its updated introduction.
- To read on the same APK, sign out and register or sign in with a reader
  account. Home, Catalog, and Reels check for changes every five seconds while open.
  Catalog also supports pull-to-refresh.

The library contains all six titles in `/home/jmlu/Manhwas/` across 16 chapters
and 391 page positions. When a chapter has a complete matching `finished/`
set, the import uses those page images once in reading order.

## Manage reels and effect prices

- Open **Manage Reels → Upload reel** in Novelle Admin. Select a published
  series, choose an MP4 from the photo picker, and tap **Publish**. The video
  must use H.264, with AAC if it has audio. The limit is 100 MiB, three minutes,
  and 1,920 pixels per side. The server needs `ffprobe` from FFmpeg to validate
  uploads.
- Turn a reel's switch off to exclude it from the reader feed. This also
  disables its playback URL. Turn the switch on to restore the same reel.
- Open **Effect prices**, select a profile effect, and enter a whole COIN price.
  Zero makes it free. Profile Studio loads the shared prices and checks again
  before charging for a new effect. The app keeps existing ownership and coin
  balances in its current on-device profile storage.

## Start the server again

From this repository, install the dependencies once if the local environment
is missing. Then start the server and keep it running while using the phone.
Check the Wi-Fi address with `ip -4 -br addr` and adjust the address if it changed.

```bash
uv venv server/.venv
uv pip install --python server/.venv/bin/python -r server/requirements.txt
server/.venv/bin/python -m uvicorn app:app --app-dir server \
  --host 172.16.151.72 --port 8765 --no-proxy-headers --no-access-log
```

Run the server on trusted private Wi-Fi. This debug setup uses HTTP, and
catalog and image URLs are reachable by devices on the network. Use
`http://172.16.151.72:8765/api/health` in the phone browser to check connectivity.
If the IP changes, rebuild and reinstall the debug APK with the new address.

```bash
flutter build apk --debug --flavor staging --no-pub \
  --dart-define=APP_ENV=lan \
  --dart-define=API_BASE_URL=http://172.16.151.72:8765/api
```

If setting up an empty library, the optional terminal commands below create an
administrator and import the initial computer-side files. Everyday publishing,
cover updates and introduction updates are available directly in Admin.

```bash
server/.venv/bin/python server/manage.py create-admin you@example.com
server/.venv/bin/python server/manage.py import /home/jmlu/Manhwas
```

The administrator command prompts for the password. The regular staging build
continues to use its configured staging API. The LAN service provides library
and account functionality, including uploads, sign-in and reader registration.
Staging-specific features such as chat, Google sign-in, and rankings are outside
this service.
