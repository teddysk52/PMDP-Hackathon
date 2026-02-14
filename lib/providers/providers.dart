import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import '../models/models.dart';
import '../services/nfc_service.dart';
import '../services/local_asset_datasource.dart';
import '../services/local_db_datasource.dart';
import '../services/location_service.dart';
import '../services/gps_sender_service.dart';
import '../repositories/auth_repository.dart';
import '../repositories/timetable_repository.dart';
import '../repositories/dispatch_repository.dart';
import '../repositories/transfer_repository.dart';
import '../repositories/passenger_repository.dart';

// ── Core services ─────────────────────────────────────────

final localDbProvider = Provider<LocalDbDataSource>((ref) {
  return LocalDbDataSource();
});

final localAssetProvider = Provider<LocalAssetDataSource>((ref) {
  return LocalAssetDataSource();
});

final nfcServiceProvider = Provider<NfcService>((ref) {
  return RealNfcService(); // Use real NFC hardware
  // return SimulatedNfcService(); // Use for testing without NFC hardware
});

// ── Repositories ──────────────────────────────────────────

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    ref.read(localAssetProvider),
    ref.read(localDbProvider),
    ref.read(nfcServiceProvider),
  );
});

final timetableRepositoryProvider = Provider<TimetableRepository>((ref) {
  return TimetableRepository(
    ref.read(localAssetProvider),
    ref.read(localDbProvider),
  );
});

final dispatchRepositoryProvider = Provider<DispatchRepository>((ref) {
  return DispatchRepository(
    ref.read(localAssetProvider),
    ref.read(localDbProvider),
  );
});

final transferRepositoryProvider = Provider<TransferRepository>((ref) {
  return TransferRepository(
    ref.read(localAssetProvider),
  );
});

final passengerRepositoryProvider = Provider<PassengerRepository>((ref) {
  return PassengerRepository(
    ref.read(localDbProvider),
  );
});

// ── Auth state ────────────────────────────────────────────

final currentDriverProvider =
    StateNotifierProvider<CurrentDriverNotifier, DriverProfile?>((ref) {
  return CurrentDriverNotifier(ref.read(authRepositoryProvider));
});

class CurrentDriverNotifier extends StateNotifier<DriverProfile?> {
  final AuthRepository _repo;

  CurrentDriverNotifier(this._repo) : super(null) {
    // Try restoring from local storage
    state = _repo.getCurrentDriver();
  }

  Future<bool> simulateLogin() async {
    final driver = await _repo.simulateLogin();
    state = driver;
    return driver != null;
  }

  Future<bool> loginWithId(String driverId) async {
    final driver = await _repo.simulateLogin(driverId: driverId);
    state = driver;
    return driver != null;
  }

  Future<bool> nfcLogin() async {
    final driver = await _repo.loginViaNfc();
    state = driver;
    return driver != null;
  }

  Future<void> logout() async {
    await _repo.logout();
    // Clear timetable data when logging out
    try {
      final tripsBox = Hive.box('trips_box');
      await tripsBox.clear();
      final settingsBox = Hive.box('settings_box');
      await settingsBox.delete('server_ip');
      await settingsBox.delete('driver_id');
    } catch (e) {
      // Ignore errors
    }
    state = null;
  }
}

// ── Trips state ───────────────────────────────────────────

final tripsProvider =
    StateNotifierProvider<TripsNotifier, AsyncValue<List<Trip>>>((ref) {
  return TripsNotifier(ref.read(timetableRepositoryProvider));
});

class TripsNotifier extends StateNotifier<AsyncValue<List<Trip>>> {
  final TimetableRepository _repo;

  TripsNotifier(this._repo) : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final trips = await _repo.loadTrips();
      state = AsyncValue.data(trips);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> updateToCrisis() async {
    state = const AsyncValue.loading();
    try {
      final trips = await _repo.updateTrips();
      state = AsyncValue.data(trips);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> reset() async {
    state = const AsyncValue.loading();
    try {
      final trips = await _repo.resetTrips();
      state = AsyncValue.data(trips);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }
}

// ── Stops ─────────────────────────────────────────────────

final stopsProvider = FutureProvider<List<Stop>>((ref) async {
  final repo = ref.read(timetableRepositoryProvider);
  return repo.loadStops();
});

// ── Dispatch messages ─────────────────────────────────────

final messagesProvider =
    StateNotifierProvider<MessagesNotifier, AsyncValue<List<DispatchMessage>>>(
        (ref) {
  return MessagesNotifier(ref.read(dispatchRepositoryProvider));
});

class MessagesNotifier
    extends StateNotifier<AsyncValue<List<DispatchMessage>>> {
  final DispatchRepository _repo;

  MessagesNotifier(this._repo) : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final messages = await _repo.loadMessages();
      state = AsyncValue.data(messages);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> sendMessage({
    required MessageCategory category,
    required String body,
    String? tripId,
    String? stopId,
    String? stopName,
    String senderName = 'Driver',
  }) async {
    try {
      await _repo.composeMessage(
        category: category,
        body: body,
        tripId: tripId,
        stopId: stopId,
        stopName: stopName,
        senderName: senderName,
      );
      // Immediately sync with server so the message is sent right away
      await _repo.syncWithServer();
      await load();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> simulateSync() async {
    try {
      await _repo.syncWithServer();
      await load();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }
}

// ── Transfer policy ───────────────────────────────────────

final transferPolicyProvider =
    StateNotifierProvider<TransferPolicyNotifier, TransferPolicy>((ref) {
  return TransferPolicyNotifier();
});

class TransferPolicyNotifier extends StateNotifier<TransferPolicy> {
  TransferPolicyNotifier()
      : super(TransferPolicy(maxHoldMinutes: 5, priorityConnections: []));

  void setMaxHold(int minutes) {
    state = TransferPolicy(
      maxHoldMinutes: minutes,
      priorityConnections: state.priorityConnections,
    );
  }
}

final priorityConnectionsProvider =
    FutureProvider<List<PriorityConnection>>((ref) async {
  final repo = ref.read(transferRepositoryProvider);
  return repo.loadConnections();
});

// ── Passenger announcements ────────────────────────────────

final announcementsProvider = StateNotifierProvider<AnnouncementsNotifier,
    List<PassengerAnnouncement>>((ref) {
  return AnnouncementsNotifier(ref.read(passengerRepositoryProvider));
});

class AnnouncementsNotifier
    extends StateNotifier<List<PassengerAnnouncement>> {
  final PassengerRepository _repo;

  AnnouncementsNotifier(this._repo) : super([]) {
    state = _repo.getAnnouncements();
  }

  Future<PassengerAnnouncement> publish({
    required String templateId,
    required String content,
  }) async {
    final ann = await _repo.publishAnnouncement(
      templateId: templateId,
      content: content,
    );
    state = _repo.getAnnouncements();
    return ann;
  }
}

// ── Last sync time ────────────────────────────────────────

final lastSyncProvider = StateProvider<DateTime?>((ref) {
  final db = ref.read(localDbProvider);
  return db.getLastSync();
});

// ── Location / GPS ────────────────────────────────────────

final locationServiceProvider = Provider<LocationService>((ref) {
  final svc = LocationService();
  ref.onDispose(() => svc.dispose());
  return svc;
});

final driverLocationProvider =
    StreamProvider<DriverLocation>((ref) {
  final svc = ref.read(locationServiceProvider);
  svc.startTracking();
  return svc.positionStream;
});

// ── GPS sender (reports position to server every 5s) ─────

final gpsSenderServiceProvider = Provider<GpsSenderService>((ref) {
  final locationSvc = ref.read(locationServiceProvider);
  final svc = GpsSenderService(locationSvc);
  ref.onDispose(() => svc.dispose());
  return svc;
});

// ── Current stop index (driver progress via GPS) ─────────

final currentStopIndexProvider = StateProvider<int>((ref) => 0);

// ── Active trip index ────────────────────────────────────

final activeTripIndexProvider = StateProvider<int>((ref) => 0);

// ── Dispatch wait extension ──────────────────────────────

/// Prodloužit čekání přípoje o X minut.
/// Modifies maxWaitMinutes and recalculates waitUntil on the transfer.
void extendTransferWait(WidgetRef ref, {
  required int tripIndex,
  required int stopIndex,
  required int transferIndex,
  required int extraMinutes,
}) {
  final tripsState = ref.read(tripsProvider);
  tripsState.whenData((trips) {
    if (tripIndex >= trips.length) return;
    final trip = trips[tripIndex];
    if (stopIndex >= trip.stops.length) return;
    final stop = trip.stops[stopIndex];
    if (transferIndex >= stop.transfers.length) return;
    stop.transfers[transferIndex].extendWait(extraMinutes);
  });
}
