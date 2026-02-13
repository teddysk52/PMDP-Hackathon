# PMDP Crisis Companion – Driver App MVP

**Offline-first mobile app for public transport drivers during a digital blackout.**

Built for PMDP (Plzeňské městské dopravní podniky) hackathon scenario — works completely offline when internet, radio networks, and real-time vehicle tracking are all down.

---

## Quick Start

### Prerequisites
1. **Flutter SDK** (3.2+): https://docs.flutter.dev/get-started/install
2. After installing, run:
   ```bash
   flutter doctor
   ```

### Run the App

```bash
cd pmdp-app

# Install dependencies
flutter pub get

# Run on connected device or emulator
flutter run

# Run on Chrome (web – good for demo)
flutter run -d chrome

# Run on iOS simulator
flutter run -d ios

# Build APK for Android
flutter build apk --release
```

---

## Project Structure

```
pmdp-app/
├── assets/                          # Offline JSON data
│   ├── drivers.json                 # Driver profiles
│   ├── stops.json                   # Stop database
│   ├── trips_today.json             # Today's timetable
│   ├── trips_update.json            # Crisis timetable (simulation)
│   ├── dispatch_inbox_seed.json     # Seed dispatch messages
│   └── priority_connections.json    # Transfer connections
├── lib/
│   ├── main.dart                    # App entry point + Hive init
│   ├── app.dart                     # Root navigator + auth gate
│   ├── theme.dart                   # Light theme, driver-grade UI
│   ├── models/                      # Data models
│   │   ├── models.dart              # Barrel export
│   │   ├── driver_profile.dart
│   │   ├── trip.dart
│   │   ├── stop.dart
│   │   ├── dispatch_message.dart
│   │   ├── transfer_policy.dart
│   │   └── passenger_announcement.dart
│   ├── services/                    # Data sources
│   │   ├── nfc_service.dart         # Abstract NFC + simulated impl
│   │   ├── local_asset_datasource.dart  # JSON asset reader
│   │   └── local_db_datasource.dart     # Hive persistence
│   ├── repositories/                # Business logic layer
│   │   ├── auth_repository.dart
│   │   ├── timetable_repository.dart
│   │   ├── dispatch_repository.dart
│   │   ├── transfer_repository.dart
│   │   └── passenger_repository.dart
│   ├── providers/                   # Riverpod state management
│   │   └── providers.dart
│   ├── screens/                     # UI screens
│   │   ├── login_screen.dart        # NFC login (simulated)
│   │   ├── home_screen.dart         # Dashboard + quick actions
│   │   ├── timetable/
│   │   │   ├── timetable_screen.dart
│   │   │   └── trip_detail_screen.dart
│   │   ├── messages/
│   │   │   ├── messages_screen.dart
│   │   │   └── compose_message_screen.dart
│   │   ├── transfer/
│   │   │   └── transfer_screen.dart
│   │   └── passenger/
│   │       ├── passenger_screen.dart
│   │       └── passenger_display_screen.dart
│   └── widgets/                     # Shared widgets
│       ├── blackout_header.dart     # "BLACKOUT MODE: ON" banner
│       ├── emergency_fab.dart       # Emergency quick actions FAB
│       └── app_shell.dart           # Bottom nav + shell
├── test/
│   └── widget_test.dart
├── pubspec.yaml
├── analysis_options.yaml
└── README.md
```

---

## Features (MVP)

### A) NFC Login (Simulated)
- Login screen with "Scan NFC Tag" button (simulated 1.5s delay)
- "Simulate NFC Scan" button for instant demo login as Driver #D1234
- Driver profile stored in Hive for session persistence
- Abstract `NfcService` interface ready for real NFC plugin integration

### B) Offline Timetable
- Today's schedule: list of trips with line, direction, times, vehicle type
- "Next Trip" card on Home dashboard
- Trip detail: full stop list with timeline view and planned times
- Crisis notes per stop (warnings, transfer holds, detours)
- "Load Crisis Timetable" button swaps to crisis schedule from `trips_update.json`
- "Reset to Original" button reverts

### C) Offline Dispatch Messages (Store-and-Forward)
- Inbox / Outbox / Sent tabs
- Quick status buttons: "Delay 5 min", "Delay 10 min", "Route blocked", "Need assistance", etc.
- Custom message composition with category, stop location, free text
- "Simulate Sync" button: delivers outbox → sent, pulls new inbox messages
- Priority message badges

### D) Transfer Coordination Assistant
- Select transfer connection from priority connections list
- Report feeder delay (quick selectors + slider)
- Rule-based hold decision engine: **HOLD / DO NOT HOLD / ASK DISPATCH**
- Configurable max hold policy (3/5/7/10 min)
- Visual decision card with reasoning

### E) Passenger Communication
- 6 announcement templates with variable substitution (stop, line, minutes)
- One-tap publish for simple templates
- Variable selection via chips for templates with placeholders
- "Passenger Display Mode" – full-screen big-text view for showing passengers
- QR code generation so passengers can scan and read the message
- Announcement history

### Emergency Quick Actions (FAB)
- Always-available red floating button
- One-tap: "I'm OK", "Need Help", "Route Blocked", "Delay 5 min", "Delay 10 min"
- Sends directly to outbox queue

---

## Architecture

```
┌──────────────────────────────────────────────────────────┐
│  SCREENS (UI)                                            │
│  Login │ Home │ Timetable │ Messages │ Transfer │ Pass.  │
├──────────────────────────────────────────────────────────┤
│  PROVIDERS (Riverpod)                                    │
│  currentDriverProvider │ tripsProvider │ messagesProvider │
│  transferPolicyProvider │ announcementsProvider           │
├──────────────────────────────────────────────────────────┤
│  REPOSITORIES (Business Logic)                            │
│  AuthRepo │ TimetableRepo │ DispatchRepo │ TransferRepo  │
├──────────────────────────────────────────────────────────┤
│  DATA SOURCES                                             │
│  LocalAssetDataSource (JSON)  │  LocalDbDataSource (Hive)│
│  NfcService (simulated)                                  │
└──────────────────────────────────────────────────────────┘
```

**Fully offline.** Zero network calls. All data from bundled JSON + local Hive storage.

---

## Tech Stack
- **Flutter** (Dart)
- **Riverpod** (state management)
- **Hive** (local persistent storage)
- **qr_flutter** (QR code generation)
- **intl** (date/time formatting)
- **uuid** (unique message IDs)

---

## Extending the MVP

### Real NFC Login
Replace `SimulatedNfcService` with a real implementation using `nfc_manager` or `flutter_nfc_kit` package. The abstract `NfcService` interface is already defined.

### Real P2P Messaging
Replace the store-and-forward simulation with Bluetooth Low Energy mesh networking (e.g., `flutter_blue_plus`) or WiFi Direct for driver-to-driver message delivery.

### Live Transfer Data
Connect the transfer engine to real GTFS-RT or SIRI feeds when network is restored. The rule-based engine can serve as a fallback.

### Push Notifications
`flutter_local_notifications` is already in `pubspec.yaml`. Wire it up to show notifications when new dispatch messages arrive during sync.

---

## License
Hackathon project – PMDP internal use.
# PMDP-Hackathon
