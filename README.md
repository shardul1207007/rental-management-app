# RentFlow — Multi-Tenant Rental Property Management & Vacancy Discovery App

Production-ready Flutter + Firebase (FlutterFire BoM v5.2.0) application supporting any rental business owner, active tenants, and public vacancy seekers from a single mobile OTP codebase.

## Quick Setup

1. **Ensure Flutter & Dart SDKs are installed** (`Flutter >= 3.44.0`, `Dart >= 3.4.0`).
2. **Generate native platform folders (if not yet created):**
   ```bash
   flutter create . --org com.rentflow.app --platforms android,ios
   ```
   *(Review `android/app/src/main/AndroidManifest.xml` and `ios/Runner/Info.plist` to keep the required camera, storage, and notification permissions.)*
3. **Configure Firebase with FlutterFire CLI:**
   ```bash
   dart pub global activate flutterfire_cli
   flutterfire configure
   ```
   This replaces `lib/firebase_options.dart` with your Firebase project credentials.
4. **Enable Firebase Services in Firebase Console:**
   - **Authentication → Sign-in method → Phone** (Enable)
   - **Cloud Firestore** (Deploy `backend/firestore.rules` & `backend/firestore.indexes.json`)
   - **Firebase Storage** (Deploy `backend/storage.rules`)
   - **Cloud Functions** (Optional/Recommended: deploy `backend/functions/` for scheduled 1st-of-month cron billing & FCM push dispatch)
   ```bash
   firebase deploy --only firestore:rules,firestore:indexes,storage,functions
   ```
5. **Run the app:**
   ```bash
   flutter pub get
   flutter run
   ```

## Project Structure
- `backend/` — Firebase Cloud Functions (`backend/functions/`), Firestore security rules & indexes, Storage rules
- `lib/backend/` — Data models (`models/`), Firebase & billing services (`services/`), state providers (`providers/`), constants & utilities (`constants/`, `utils/`)
- `lib/frontend/` — UI screens (`screens/auth/`, `screens/discovery/`, `screens/owner/`, `screens/tenant/`), reusable widgets (`widgets/`), theme (`theme/`), and localization (`localization/`)

## Localization
Built-in runtime localization supports:
- **English (`en`)**
- **Marathi (`mr` - मराठी)**
- **Hindi (`hi` - हिन्दी)**
