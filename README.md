# Doll's Manga Mobile

Flutter-д суурилсан **Doll's Manga Mobile** клиент аппликейшн.

Энэхүү repository нь зөвхөн **mobile frontend** агуулна. Backend, database болон бусад server-side service нь одоо байгаа Doll's Manga Express API-г ашиглана.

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
git clone https://github.com/dollsmanga0921-prog/DollsmangaMobileApp.git
cd DollsmangaMobileApp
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
[catalog APIs](docs/catalog-api.md) for setup, request behavior, live smoke checks,
and remaining data services. Use `DOLLS_MOCK_CATALOG=true` only to select the
bundled manga demo explicitly.

Reading history, chapter audio, comments and chat use the backend too; see
[community APIs](docs/community-api.md) for the switches (`DOLLS_MOCK_DATA`,
`WEB_BASE_URL`), behavior and open questions for the backend.

Profile/bookmark data temporarily use isolated local mocks as requested.
See [account APIs](docs/account-api.md) for avatar upload, age consent and
bookmark synchronization. Set DOLLS_MOCK_ACCOUNT_DATA=false explicitly to
enable the real account adapter after confirming its GET response fixtures.

See the [latest dev integration notes](docs/dev-integration-20261025.md) for
the current verification results, and the
[earlier integration notes](docs/dev-integration-20261023.md) for local backup
details.
