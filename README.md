# Novelle

Flutter-д суурилсан **Novelle** клиент аппликейшн.

The Flutter app can use the hosted API or the [Novelle LAN server](DEMO_SETUP.md)
included in this repository. The LAN server uses FastAPI and SQLite.

## Architecture

```text
Flutter Mobile App
        ↓
     HTTPS API
        ↓
Existing Express Backend
        ↓
      Prisma
        ↓
   PostgreSQL
```
--

## Requirements

Development environment:

- Flutter **3.47.2 stable**
- Dart **3.13.2**
- Android SDK **36**
- VS Code — үндсэн development editor
- Android Studio — Android SDK / Emulator / Device Manager-д ашиглана
- Git
- Android physical device эсвэл Android Emulator

Environment шалгах:

```bash
flutter --version
flutter doctor
```

`flutter doctor` дээр:

```text
No issues found!
```

гарах нь зөв.

---

## Project Setup

Repository clone хийх:

```bash
git clone https://github.com/Ulmj7/FemManga.git rosellemanhwa
cd rosellemanhwa
```

Dependency татах:

```bash
flutter pub get
```

Environment шалгах:

```bash
flutter doctor
```

Холбогдсон төхөөрөмжүүдийг харах:

```bash
flutter devices
```

App ажиллуулах:

```bash
flutter run --flavor staging
```

Android debug APK үүсгэх:

```bash
flutter build apk --debug --flavor staging
```



## Verification

Run these local checks before sharing changes:

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --flavor staging --no-pub
```

Linux uses screenshot baselines in `test/goldens/linux/`; the existing Windows
baselines remain in `test/goldens/`. Mobile authentication and the Home/catalog
now use the backend by default. See [mobile auth](docs/mobile-auth.md) and
[catalog APIs](docs/catalog-api.md) for setup, request behavior, and live smoke
checks.

Reading history, chapter audio, comments and chat use the hosted API where
available. See [community APIs](docs/community-api.md) for backend behavior and
`WEB_BASE_URL` configuration.

Hosted builds use the [account API](docs/account-api.md) for account and bookmark
data. The LAN build stores account preferences and bookmarks on the device.

See the [latest dev integration notes](docs/dev-integration-20261025.md) for
the current verification results, and the
[earlier integration notes](docs/dev-integration-20261023.md) for local backup
details.
