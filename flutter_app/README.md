# MôBus — Flutter + Firebase (Android, iOS, Web Admin & School Portal)

Complete Flutter source code wired to the **exact same Firebase project and Cloud Firestore database** as the live MôBus web application.

## Connected Firebase Project
- **Project ID:** `enhanced-grail-p3rp2`
- **Firestore Database ID:** `ai-studio-mbustransportees-c0563c9e-2883-4169-86a7-f34cebcf1614`
- **Auth Domain:** `enhanced-grail-p3rp2.firebaseapp.com`

> Both this Flutter app and the web Hub share live data in real time (trips, GPS coordinates, boarding/dropoff PINs, attendance events, incidents, invoices, contracts, and school rosters).

## Folder Structure
- `lib/main.dart` — App entrypoint & Firebase initialization
- `lib/firebase_options.dart` — Firebase project options
- `lib/theme/mobus_theme.dart` — Brand light/dark Material 3 themes (`#E00000` red / `#09090B` dark)
- `lib/models/mobus_models.dart` — Strongly typed Firestore data models
- `lib/services/firebase_service.dart` — Auth, real-time Firestore streams, GPS updates, PIN validation/rotation, Multicaixa intents, School & Admin actions
- `lib/widgets/live_route_map.dart` — Interactive OpenStreetMap (`flutter_map`) with route polylines, stops & live bus markers
- `lib/screens/auth_gate_screen.dart` — Email/Password & username sign-in screen
- `lib/screens/home_shell.dart` — Role-aware navigation shell (Super Admins can switch across all 4 portals)
- `lib/screens/parent_home_screen.dart` — Parent/Guardian 5-tab app (filtered live map + ETA + 500m banner + delay alerts, handover PIN reveal/copy/rotate, absence modal/undo, live-pricing Multicaixa payments, read-state alerts, profile)
- `lib/screens/owner_home_screen.dart` — Vehicle Owner / Fleet Partner portal (vehicles, DNVT/insurance compliance, settlement estimate, maintenance report)
- `lib/screens/legal_compliance_screen.dart` — Privacy Policy, Terms of Service, and Account Deletion request flow (Google Play & App Store compliance)
- `lib/screens/driver_home_screen.dart` — Driver 3-tab app (assigned trip & morning/afternoon selector, guided state machine with mandatory empty-bus sweep, Android/iOS background GPS, offline sync queue, manifest filters, PIN retry lockout, call/WhatsApp guardian & maps navigation, delay & confirmed SOS modals)
- `lib/screens/school_portal_screen.dart` — School Portal 5-tab app (KPIs + live map + school switcher, searchable students with PIN rotate/copy & guardian linking/call/WhatsApp, driver CRUD & status/shift control, fleet compliance/assignment/status, recurring route schedules & change requests)
- `lib/screens/admin_panel_screen.dart` — Central Admin Panel 6-tab console (global KPIs + route-filtered live fleet map, contract & school change requests, incident triage with resolution notes, invoice reconciliation + live pricing/Multicaixa config, schools & fleet management, user RBAC & audit trail)
- `android/app/src/main/AndroidManifest.xml` — Android foreground/background location, notification, and dial/maps intent permissions
- `ios/Runner/Info.plist` — iOS location usage descriptions, background modes, and URL schemes

## Run Locally in VS Code & Build APK in Android Studio

1. **Install Flutter SDK** (3.22+ recommended) and Android Studio (with Android SDK & Command-line Tools).
2. Copy the `flutter_app/` folder to your computer and open it in **VS Code**.
3. Generate platform runner files if not present (`android/` gradle files, `ios/` Runner):
   ```bash
   flutter create . --org ao.mobus --project-name mobus_app
   ```
   *(This preserves `lib/` and `pubspec.yaml` while generating Android/iOS/Web build wrappers.)*
4. Install packages and generate the real **MôBus** Android/iOS launcher icon:
   ```bash
   flutter pub get
   dart run flutter_launcher_icons
   ```
5. Connect your Firebase Android/iOS apps (adds `google-services.json`, `GoogleService-Info.plist`, and updates `lib/firebase_options.dart` with your Android/iOS API keys):
   ```bash
   dart pub global activate flutterfire_cli
   flutterfire configure --project=enhanced-grail-p3rp2
   ```
   *(Important: keep `databaseId: 'ai-studio-mbustransportees-c0563c9e-2883-4169-86a7-f34cebcf1614'` in `MobusFirebaseService` so it uses the same Firestore database as the web app.)*
6. In **Firebase Console → Authentication → Sign-in method**:
   - Enable **Email/Password** authentication (no Google Sign-In / Gmail required).
   - Add your initial users in **Authentication → Users** (e.g. `admin@mobus.com` — typing `admin` at login maps automatically to `admin@mobus.com` — plus school admin, driver, parent).
   - To grant Super Admin access, create a document in Firestore at `admins/<USER_UID>` with fields `{ "uid": "<USER_UID>", "role": "mobuss_super_admin", "grantedAt": "<ISO_DATE>" }`.
7. Run or build **separate APKs for Client & Driver**:
   ```bash
   # MôBus Cliente APK (Parents & Vehicle Owners)
   flutter build apk --release -t lib/main_client.dart

   # MôBus Motorista APK (Drivers)
   flutter build apk --release -t lib/main_driver.dart

   # Run either target in the Android emulator / device
   flutter run -t lib/main_client.dart
   flutter run -t lib/main_driver.dart

   # Run unified Admin / School Portal in Chrome
   flutter run -d chrome
   ```
   **Optional — distinct app names & package IDs (so both install side-by-side):**
   Add `productFlavors` inside `android { ... }` in `android/app/build.gradle.kts`:
   ```kotlin
   flavorDimensions += "app"
   productFlavors {
       create("client") {
           dimension = "app"
           applicationId = "ao.mobus.client"
           resValue("string", "app_name", "MôBus Cliente")
       }
       create("driver") {
           dimension = "app"
           applicationId = "ao.mobus.driver"
           resValue("string", "app_name", "MôBus Motorista")
       }
   }
   ```
   And change `android:label="MôBus"` in `android/app/src/main/AndroidManifest.xml` to `android:label="@string/app_name"`. Then build with:
   ```bash
   flutter build apk --release --flavor client -t lib/main_client.dart
   flutter build apk --release --flavor driver -t lib/main_driver.dart
   ```
   Outputs:
   - `build/app/outputs/flutter-apk/app-client-release.apk` (`ao.mobus.client`)
   - `build/app/outputs/flutter-apk/app-driver-release.apk` (`ao.mobus.driver`)

   *(For Google Play, replace `apk` with `appbundle`; for iOS on macOS, use `flutter build ipa --release -t lib/main_client.dart` or `lib/main_driver.dart`.)*

## Production Launch Checklist
- **Firebase Authentication:** Keep **Email/Password** enabled. Create accounts for your Super Admin, School Admins, Drivers, and Parents (bare usernames like `admin` automatically map to `<username>@mobus.com`).
- **Super Admin Marker:** Add Firestore doc `admins/<USER_UID>` with `{ "uid": "<USER_UID>", "role": "mobuss_super_admin", "grantedAt": "<ISO_DATE>" }`.
- **Android 14+ Foreground Location:** `GeolocatorLocationService` with `foregroundServiceType="location"` is already declared in `android/app/src/main/AndroidManifest.xml`.
- **iOS Permissions:** Location prompts, background modes, and URL schemes are already configured in `ios/Runner/Info.plist`.
- **Flutter 3.27+ note:** If `flutter analyze` flags `CardTheme` in `lib/theme/mobus_theme.dart`, rename those two constructors to `CardThemeData`.
- **Security Rules Review:** Review and tighten `firestore.rules` before launching broadly, especially around driver/school/staff account verification and real payment webhooks (Multicaixa Express).

