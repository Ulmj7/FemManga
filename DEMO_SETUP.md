# Novelle on your local Wi-Fi

Novelle Admin and the reader are in the same Android app. The LAN APK points at
`http://172.16.151.72:8765/api`. The local FastAPI service stores accounts,
titles, chapters, and image references in SQLite. Its database and media live in
`server/data/` on this computer. Both the catalog and Admin use that library.

## Install and use the APK

Install `build/novelle-lan/Novelle-LAN.apk` on Android and
connect the phone to the same Wi-Fi as the computer. With USB debugging
enabled and the device authorized, you can also install it from the repository.

```bash
adb devices -l
adb install -r build/novelle-lan/Novelle-LAN.apk
```

- Sign in with the provisioned administrator account to open **Novelle Admin**.
- Tap **Add manhwa** to create a title, then open it from the **Manhwa** list.
- Tap **Upload chapter**, enter a chapter number, and use **Choose chapter folder**
  on Android. Open the folder and tap **Use this folder**. You can also select
  individual pages.
- A chapter folder can contain up to 500 JPEG, PNG, or WebP pages and 500 MiB in
  total. Name pages consecutively, starting at 0 or 1. For example, `0.jpg`,
  `1.webp`, and `2.png` publish in that order. Check the selected page count
  before tapping **Publish**.
  Number the page filenames in reading order. Tap **Publish** to make them
  available in the reader. Each chapter number can only be used once per manhwa.
- Use **Edit manhwa** to change its title, description, or cover. Use the trash
  button next to a chapter to delete it. **Delete manhwa** also removes its
  chapters and linked reels.
- **Edit manhwa → Publication status** controls its catalog badge and filters.
  A **Completed** title with published chapters can appear in the Completed row.
- To read on the same APK, sign out and register or sign in with a reader
  account. Home, Catalog, manhwa details, and Reels check for changes every five
  seconds while open.
  Catalog also supports pull-to-refresh.

The library contains all six titles in `/home/jmlu/Manhwas/` across 16 chapters
and 391 page positions. When a chapter has a complete matching `finished/`
set, the import uses those page images once in reading order.

## Manage Home

- Open **Manage Home**. Set a row to **Automatic**, **Select titles**, or
  **Hidden**. Use the arrows to set the order of selected titles.
- Toggle **Continue reading** and **Reader notes** as needed. To post an
  announcement, enter text and select the manhwa it should open. Clear the
  text to remove the announcement.
- Tap **Publish Home**. An open reader Home checks for updates every five
  seconds. Automatic rows use the published library, and Continue reading
  appears when a signed-in reader has saved progress.

## Manage reels and profile prices

- Open **Manage Reels → Upload reel** in Novelle Admin. Select a published
  series, choose an MP4 in Android Files, and tap **Publish**. The video
  must use H.264, with AAC if it has audio. The limit is 100 MiB, three minutes,
  and 1,920 pixels per side. The server needs `ffprobe` from FFmpeg to validate
  uploads.
- Turn a reel's switch off to exclude it from the reader feed. This also
  disables its playback URL. Turn the switch on to restore the same reel.
- Open **Profile prices** and select an avatar decoration, frame, effect, or
  background. Enter a whole COIN price or tap **Make free**. Open Profile Studio
  screens receive price updates as soon as they are saved, and the app checks
  current prices before charging for a new item. Ownership and COIN balances
  remain in the device's profile storage.

## Run Novelle on the Android emulator

Start the API on the laptop's loopback address. The Android Emulator reaches
that listener at `10.0.2.2`, including when the laptop changes Wi-Fi networks.

```bash
server/.venv/bin/python -m uvicorn app:app --app-dir server \
  --host 127.0.0.1 --port 8765 --no-proxy-headers --no-access-log
```

Start the emulator from a second terminal. Stop the device in Android Studio
first if it is already running. These graphics settings help avoid crashes
when previewing effects in Profile Studio.

```bash
emulator -avd Medium_Phone_API_37.0 -gpu lavapipe -no-snapshot -cores 4
```

If the emulator window still closes during file selection, start it with
GPU emulation and the virtual cameras disabled.

```bash
emulator -avd Medium_Phone_API_37.0 -gpu off -no-snapshot -no-boot-anim \
  -cores 3 -camera-back none -camera-front none
```

After Android finishes booting, build and install the emulator APK from
another terminal. Use the LAN APK for a physical Android device.

```bash
flutter build apk --debug --flavor staging --no-pub --target-platform android-x64 \
  --dart-define=APP_ENV=lan --dart-define=API_BASE_URL=http://10.0.2.2:8765/api
adb -e install -r build/app/outputs/flutter-apk/app-staging-debug.apk
```

Launch the installed staging debug APK with software rendering.

```bash
adb -e shell am force-stop mn.dollsmanga.mobile.dev
adb -e shell am start -n mn.dollsmanga.mobile.dev/mn.dollsmanga.mobile.MainActivity \
  --ez enable-impeller false --ez enable-software-rendering true
```

When launching from Android Studio, add `--no-enable-impeller`,
`--enable-software-rendering`, and the two `--dart-define` arguments above to
the Flutter run configuration for this emulator.

### Copy chapter images to the emulator

Use ADB to copy a uniquely named folder of page images to the emulator.

```bash
adb -e shell mkdir -p /sdcard/Pictures
adb -e push "/path/to/Chapter 12" /sdcard/Pictures/
```

In **Novelle Admin → Manhwa**, open the title and tap **Upload chapter**.
Enter the chapter number and tap **Choose chapter folder**. In Android Files,
open the emulator's internal storage, then **Pictures** and the chapter folder.
Tap **Use this folder**, confirm, and then tap **Publish** in Novelle.
For standalone chapter images, tap **Choose page images** and select the files.
For a standalone cover, tap **Edit manhwa → Choose cover**, then **Save**.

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
mkdir -p build/novelle-lan
cp build/app/outputs/flutter-apk/app-staging-debug.apk build/novelle-lan/Novelle-LAN.apk
```

If setting up an empty library, the optional terminal commands below create an
administrator and import the initial computer-side files. Admin handles chapter
publishing, catalog edits and deletions, and profile pricing.

```bash
server/.venv/bin/python server/manage.py create-admin you@example.com
server/.venv/bin/python server/manage.py import /home/jmlu/Manhwas
```

The administrator command prompts for the password. The regular staging build
continues to use its configured staging API. The LAN service provides library
and account functionality, including uploads, sign-in and reader registration.
Staging-specific features such as chat, Google sign-in, and rankings are outside
this service.
