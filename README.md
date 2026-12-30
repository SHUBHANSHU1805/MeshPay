# MeshPay

Offline-first UPI-style payments over a peer-to-peer phone mesh, paired with a NeoPOP-styled Flutter app and a Phase 1 Dart backend service.

> **Prototype notice:** MeshPay currently operates as a **closed-loop demo wallet** with three sandbox accounts (`anjaney@meshpay`, `shubhanshu@meshpay`, `shikhar@meshpay`). It does **not** connect to NPCI or real Indian bank accounts — real-money UPI operation requires a licensed PSP sponsor bank and NPCI/RBI approval.

---

## Features

- **NeoPOP UI & Flow**: 4-step onboarding (Welcome → How Mesh Works → Account & PIN Setup → Ready), progressive inline 4-digit PIN entry with auto-submit, live hop progress, animated success/failure cards, and expandable transaction history with swipe/long-press delete and **Pay again**.
- **Privacy-First Balance Screen**: Balance stays blurred (`ImageFiltered`) until the user enters a valid 4-digit UPI PIN. `FLAG_SECURE` is enabled on Android to block screenshots and screen recording.
- **Offline P2P Mesh (Android)**: Uses Google Nearby Connections (`Strategy.P2P_CLUSTER` over Bluetooth/BLE/Wi-Fi Direct) to exchange encrypted packets and `ACK`s directly across nearby Android phones with no server or internet required.
- **Live Mesh Monitor (`Mesh` tab)**: Visualizes `Layer A → Layer B → Layer C → Bridge → Server`, connected Nearby peers, gossip rounds, packet pool size, and includes **Test tamper attack** (`400`) and **Test duplicate upload** (`409`) checks.
- **QR Scanning**: Live camera scanner (`mobile_scanner`) with `upi://pay?pa=...&am=...&tn=...` URI parsing, plus nearby node quick-pick cards and manual URI paste.
- **Local Persistence**: Accounts, PBKDF2 PIN hashes, balances, history, replay/claim sets, and queued `relayPool` packets persist across restarts via `SharedPreferences`.
- **Phase 1 Backend API (`../backend`)**: Dart (`shelf` + `shelf_router`) REST API with a production PostgreSQL double-entry ledger schema (`../backend/sql/schema.sql`), HS256 JWT auth, and `Ed25519` signed offline mesh settlement.

---

## Project Structure

```text
MeshPay/
├── mesh_pay/                       # Flutter mobile app
│   ├── lib/
│   │   ├── main.dart               # App entry, MainScaffold, routing, incoming alerts
│   │   ├── backend.dart            # Crypto, mesh gossip, settlement, persistence
│   │   ├── nearby_mesh.dart        # Android Nearby Connections P2P service
│   │   ├── device_crypto.dart      # Per-device Ed25519 keys (flutter_secure_storage)
│   │   ├── api_client.dart         # REST client for Phase 1 backend API
│   │   ├── theme/neopop_theme.dart
│   │   ├── widgets/                # NeoPOP components, MeshView, animated result cards
│   │   └── screens/                # Onboarding, Pay, Scan, Mesh, Balance, History, Settings, FAQ, Legal, Login
│   ├── android/app/                # Permissions, FLAG_SECURE, optional keystore.properties signing
│   └── test/widget_test.dart       # Unit + widget tests
└── backend/                        # Phase 1 Dart API service
    ├── bin/server.dart             # HTTP entrypoint (default port 8080)
    ├── lib/                        # AuthCrypto, LedgerStore, Shelf routes, models
    ├── sql/schema.sql              # Production PostgreSQL double-entry ledger schema
    └── test/backend_test.dart      # Backend auth, ledger & Ed25519 settlement tests
```

---

## Security Model

- **Payload Encryption (Local P2P Mesh):** `AES-256-GCM` with transaction ID bound as AAD; packets carry a hop `TTL` (starts at `5`).
- **Per-Device Asymmetric Keys (Phase 1/2 Backend Flow):** Each device generates an `Ed25519` keypair stored in Android Keystore / iOS Keychain (`flutter_secure_storage`). Signed mesh envelopes (`createSignedMeshEnvelope`) authenticate transfers **without sending the PIN or PIN hash** over relays.
- **PIN Storage:** 4-digit PINs are hashed with a random 16-byte salt using `PBKDF2-HMAC-SHA256` (120,000 rounds) and compared in constant time.
- **Replay / Duplicate Prevention:** `SHA-256(ciphertext / payload)` is claimed before decryption/settlement so duplicate gossip copies settle at most once (`409`).
- **Screen Protection:** Android `MainActivity` sets `WindowManager.LayoutParams.FLAG_SECURE`.

> **Note:** The local 3-phone offline demo mode still uses a shared deterministic cluster key (`meshpay-offline-cluster-v1-key` in `lib/backend.dart`) so standalone APKs can exchange packets without a server. Production flows should use the `Ed25519` signed envelope path against the backend API.

---

## Getting Started

### Prerequisites
- **Flutter SDK** (`>= 3.0.0` Dart SDK)
- **Android SDK** (platform `36`, `minSdk 24`) for Android builds
- **macOS + Xcode** if building for iOS (iOS builds cannot be compiled on Windows)

### 1. Run the Flutter App
```powershell
cd mesh_pay
flutter pub get
flutter run
```

### 2. Run Tests & Analyzer
```powershell
cd mesh_pay
flutter analyze
flutter test
```

### 3. Build Release APK (Android)
```powershell
cd mesh_pay
flutter build apk --release
```
Output: `mesh_pay/build/app/outputs/flutter-apk/app-release.apk`

For Play Store signing, replace `applicationId` in `android/app/build.gradle.kts` and provide `android/keystore.properties` (kept out of git). Without `keystore.properties`, release builds fall back to debug signing for sideload testing.

### 4. Run the Phase 1 Backend Server (Optional)
```powershell
cd backend
dart pub get
dart test
dart run bin/server.dart
```
Default listen address: `http://0.0.0.0:8080` (override with `PORT` and set `MESHPAY_JWT_SECRET` in production).

Seeded sandbox accounts (default PIN `1234` on the backend):
- `anjaney@meshpay` — ₹5,000
- `shubhanshu@meshpay` — ₹3,000
- `shikhar@meshpay` — ₹2,000

Configure the server URL and inspect your device's `Ed25519` public key fingerprint inside the app under **Settings → Backend Server & Device Key**.

---

## Testing Across 3 Android Phones (Pure Offline Mesh)

1. Install `app-release.apk` on 3 Android phones (Android 7.0+ / API 24+).
2. Turn **Bluetooth ON** and **Location (GPS) ON** on all 3 phones (mobile data / Wi-Fi can stay OFF).
3. Complete onboarding and pick a different account on each phone (`Anjaney`, `Shubhanshu`, `Shikhar`), setting a 4-digit PIN.
4. Tap **Enable** on the **Nearby P2P radio off** banner (on **Pay** or **Mesh**) and grant Bluetooth, Location, and Nearby Devices permissions.
5. Wait until peers show as connected in the **Mesh** tab, then send a payment from any account to any other account (`anjaney@meshpay`, `shubhanshu@meshpay`, or `shikhar@meshpay`).
   - If the recipient's phone is connected (directly or via the 3rd phone relaying), it settles automatically and displays a `"Received ₹... from ..."` banner.
   - If the recipient's phone is closed at send time, tap **Done (Auto-Sync in Mesh)**; queued packets remain in `relayPool` and deliver when the recipient reconnects.

---

## Limitations & Roadmap

- **Android-only offline P2P:** `nearby_connections` wraps Google Nearby Connections (Android only). Cross-platform Android ↔ iPhone offline mesh requires a shared transport such as BLE GATT or a local Wi-Fi server.
- **iOS builds:** Require macOS with Xcode (or a macOS CI runner).
- **Database swap:** `backend/lib/ledger_store.dart` is currently in-memory; swap it with a PostgreSQL repository using `backend/sql/schema.sql` for durable server storage.
- **Real UPI settlement:** Requires company incorporation, a sponsor PSP bank (TPAP onboarding), NPCI certification & Common Library integration, RBI data localization, and store compliance review.
