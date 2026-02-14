import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'providers/providers.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'screens/timetable/timetable_screen.dart';
import 'screens/messages/messages_screen.dart';
import 'screens/transfer/transfer_screen.dart';
import 'screens/map_screen.dart';
import 'screens/timetable_waiting_screen.dart';
import 'services/caching_tile_provider.dart';
import 'services/gps_sender_service.dart';
import 'services/timetable_sync_service.dart';
import 'widgets/app_shell.dart';

class PmdpApp extends ConsumerWidget {
  const PmdpApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const _AppNavigator();
  }
}

class _AppNavigator extends ConsumerStatefulWidget {
  const _AppNavigator();

  @override
  ConsumerState<_AppNavigator> createState() => _AppNavigatorState();
}

class _AppNavigatorState extends ConsumerState<_AppNavigator> {
  int _currentTab = 0;
  final TimetableSyncService _syncService = TimetableSyncService();
  bool _isInitialized = false;
  bool _hasTimetable = false;
  Timer? _messageSyncTimer;

  @override
  void initState() {
    super.initState();
    _initializeSync();
  }

  Future<void> _initializeSync() async {
    await _syncService.initialize();
    
    // Auto-configure driver ID from logged-in driver
    final driver = ref.read(currentDriverProvider);
    if (driver != null) {
      final currentDriverId = _syncService.getDriverId();
      // Update driver ID if not set or different
      if (currentDriverId != driver.id) {
        final serverIp = _syncService.getServerIp();
        final serverPort = _syncService.getServerPort();
        if (serverIp != null && serverIp.isNotEmpty) {
          await _syncService.setServerConnection(
            serverIp: serverIp,
            serverPort: serverPort,
            driverId: driver.id,
          );
        }
      }
    }
    
    // Check if we have a timetable
    final tripsBox = Hive.box('trips_box');
    final trips = tripsBox.get('timetable_jobs');
    final hasTimetable = trips != null && trips is List && trips.isNotEmpty;

    setState(() {
      _hasTimetable = hasTimetable;
      _isInitialized = true;
    });

    // If no timetable and configured, start polling
    if (!hasTimetable && _syncService.isConfigured()) {
      _syncService.startPolling();
    }

    // If we already have a timetable, start GPS sender
    if (hasTimetable) {
      _startGpsSender();
    }

    // Listen for timetable updates
    _startListeningForTimetable();

    // Pre-cache map tiles for Plzeň in background
    _preCacheMapTiles();
  }

  Future<void> _preCacheMapTiles() async {
    try {
      final count = await CachingTileProvider.getCachedTileCount();
      if (count < 50) {
        // Not enough tiles cached, download Plzeň area
        await CachingTileProvider.preCachePlzen();
      }
    } catch (_) {
      // Silently fail – tiles will be cached on-demand
    }
  }

  void _startListeningForTimetable() {
    // Check every second if timetable appeared (polling happens in background)
    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 1));
      if (!mounted) return false;
      
      final tripsBox = Hive.box('trips_box');
      final trips = tripsBox.get('timetable_jobs');
      final hasTimetable = trips != null && trips is List && trips.isNotEmpty;

      if (hasTimetable && !_hasTimetable) {
        setState(() {
          _hasTimetable = true;
        });
        // Reload trips from synced timetable
        ref.read(tripsProvider.notifier).load();
        // Start GPS reporting to server
        _startGpsSender();
        return false; // Stop checking
      }

      return !_hasTimetable && mounted;
    });
  }

  void _startGpsSender() {
    final gpsSender = ref.read(gpsSenderServiceProvider);

    // Read vehicleId & lineNumber from the active trip
    final tripsState = ref.read(tripsProvider);
    final tripIdx = ref.read(activeTripIndexProvider);
    tripsState.whenData((trips) {
      if (trips.isNotEmpty) {
        final trip = tripIdx < trips.length ? trips[tripIdx] : trips.first;
        gpsSender.setActiveVehicle(
          vehicleId: trip.vehicleId,
          lineNumber: trip.lineNumber,
        );
      }
    });

    // Pass driver name from the logged-in profile
    final driver = ref.read(currentDriverProvider);
    gpsSender.setDriverName(driver?.name);

    gpsSender.start();

    _startMessageSync();
  }

  void _startMessageSync() {
    _messageSyncTimer?.cancel();
    _messageSyncTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted) return;
      ref.read(messagesProvider.notifier).simulateSync();
    });
  }

  @override
  void dispose() {
    _messageSyncTimer?.cancel();
    _syncService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final driver = ref.watch(currentDriverProvider);

    if (driver == null) {
      return const LoginScreen();
    }

    // Show waiting screen if no timetable
    if (!_hasTimetable && _isInitialized) {
      return TimetableWaitingScreen(syncService: _syncService);
    }

    return AppShell(
      currentIndex: _currentTab,
      onTabChanged: (index) => setState(() => _currentTab = index),
      children: [
        HomeScreen(
          onGoToTimetable: () => setState(() => _currentTab = 1),
          onGoToMessages: () => setState(() => _currentTab = 3),
          onGoToPassenger: () {},
          onGoToMap: () => setState(() => _currentTab = 2),
          onGoToTransfer: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const TransferScreen()),
            );
          },
        ),
        const TimetableScreen(),
        const MapScreen(),
        const MessagesScreen(),
      ],
    );
  }
}
