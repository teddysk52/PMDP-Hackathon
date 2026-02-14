import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import '../providers/providers.dart';
import '../models/models.dart';
import '../services/gps_sender_service.dart';
import '../services/location_service.dart';

// ═══════════════════════════════════════════════════════════════
//  HOME — operational crisis dashboard with REAL GPS walking test
//  Walk to stop → auto-detected via Geolocator.distanceBetween.
//  Arrival radius = 15m. Auto-advance after 1.5s confirmation.
// ═══════════════════════════════════════════════════════════════

const double _arrivalRadius = 5.0;
const Duration _confirmationDelay = Duration(milliseconds: 1500);

class HomeScreen extends ConsumerStatefulWidget {
  final VoidCallback onGoToTimetable;
  final VoidCallback onGoToMessages;
  final VoidCallback onGoToTransfer;
  final VoidCallback onGoToPassenger;
  final VoidCallback onGoToMap;

  const HomeScreen({
    super.key,
    required this.onGoToTimetable,
    required this.onGoToMessages,
    required this.onGoToTransfer,
    required this.onGoToPassenger,
    required this.onGoToMap,
  });

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  Timer? _clock;
  DateTime _now = DateTime.now();

  double? _driverLat;
  double? _driverLng;
  double? _distToCurrentStop;
  bool _gpsActive = false;
  bool _tripFinished = false;
  bool _showingConfirmation = false; // true during 1.5s "Příjezd potvrzen"

  final Set<int> _arrivedStops = {};

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  void _onGpsUpdate(DriverLocation loc) {
    if (!mounted || _showingConfirmation) return;
    _driverLat = loc.lat;
    _driverLng = loc.lng;

    final tripsState = ref.read(tripsProvider);
    final tripIdx = ref.read(activeTripIndexProvider);
    final stopIdx = ref.read(currentStopIndexProvider);

    double? newDist;
    tripsState.whenData((trips) {
      if (trips.isEmpty) return;
      final trip = tripIdx < trips.length ? trips[tripIdx] : trips.first;
      if (stopIdx >= trip.stops.length) return;

      final currentStop = trip.stops[stopIdx];
      final sLat = currentStop.lat;
      final sLng = currentStop.lng;
      if (sLat == null || sLng == null) return;

      // Use Geolocator.distanceBetween for accurate distance
      newDist = Geolocator.distanceBetween(loc.lat, loc.lng, sLat, sLng);
    });

    // Always update GPS active state + distance in one setState
    setState(() {
      _gpsActive = true;
      if (newDist != null) _distToCurrentStop = newDist;
    });

    if (newDist == null) return;
    final dist = newDist!;

    // ── Push rich trip context to GPS sender on every tick ──
    tripsState.whenData((trips) {
      if (trips.isEmpty) return;
      final trip = tripIdx < trips.length ? trips[tripIdx] : trips.first;
      if (stopIdx >= trip.stops.length) return;

      final stop = trip.stops[stopIdx];
      final nextStop = stopIdx + 1 < trip.stops.length
          ? trip.stops[stopIdx + 1]
          : null;

      // Compute delay: (now − scheduled arrival) in minutes
      int delayMin = 0;
      if (stop.arrivalTime != null) {
        delayMin = _now.difference(stop.arrivalTime!).inMinutes;
      }

      ref.read(gpsSenderServiceProvider).updateTripContext(
            direction: trip.direction,
            currentStopName: stop.name,
            nextStopName: nextStop?.name,
            currentStopIndex: stopIdx,
            totalStops: trip.stops.length,
            delayMinutes: delayMin,
            scheduledArrival: stop.arrivalFormatted,
          );
    });

    tripsState.whenData((trips) {
      if (trips.isEmpty) return;
      final trip = tripIdx < trips.length ? trips[tripIdx] : trips.first;
      if (stopIdx >= trip.stops.length) return;

      if (dist <= _arrivalRadius && !_arrivedStops.contains(stopIdx)) {
        _arrivedStops.add(stopIdx);

        final isLastStop = stopIdx >= trip.stops.length - 1;

        if (isLastStop) {
          // Final stop reached
          setState(() {
            _showingConfirmation = true;
            _tripFinished = true;
          });
        } else {
          // Show confirmation text, then auto-advance after delay
          setState(() => _showingConfirmation = true);
          Future.delayed(_confirmationDelay, () {
            if (!mounted) return;
            ref.read(currentStopIndexProvider.notifier).state = stopIdx + 1;
            setState(() {
              _showingConfirmation = false;
              _distToCurrentStop = null; // reset until next GPS tick
            });
          });
        }
      }
    });
  }

  void _resetTrip() {
    _arrivedStops.clear();
    _tripFinished = false;
    _distToCurrentStop = null;
    ref.read(currentStopIndexProvider.notifier).state = 0;
    setState(() {});
  }

  void _loadNextTrip() {
    final tripsState = ref.read(tripsProvider);
    final currentIdx = ref.read(activeTripIndexProvider);
    tripsState.whenData((trips) {
      if (currentIdx < trips.length - 1) {
        ref.read(activeTripIndexProvider.notifier).state = currentIdx + 1;
        _arrivedStops.clear();
        _tripFinished = false;
        _distToCurrentStop = null;
        ref.read(currentStopIndexProvider.notifier).state = 0;
        setState(() {});
        
        final nextTrip = trips[currentIdx + 1];
        // Update GPS sender with new vehicle info
        ref.read(gpsSenderServiceProvider).setActiveVehicle(
          vehicleId: nextTrip.vehicleId,
          lineNumber: nextTrip.lineNumber,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Načten spoj ${nextTrip.lineNumber} ${nextTrip.direction}'),
            backgroundColor: const Color(0xFF059669),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tripsAsync = ref.watch(tripsProvider);
    final stopIdx = ref.watch(currentStopIndexProvider);
    final tripIdx = ref.watch(activeTripIndexProvider);

    ref.listen<AsyncValue<DriverLocation>>(driverLocationProvider,
        (_, next) {
      next.whenData(_onGpsUpdate);
      // If GPS error, mark GPS as inactive and update UI
      next.whenOrNull(error: (err, _) {
        if (mounted) {
          setState(() {
            _gpsActive = false;
          });
        }
      });
    });

    // Get GPS error message if any
    final gpsState = ref.watch(driverLocationProvider);
    final gpsError = gpsState.whenOrNull<String>(error: (err, _) => err.toString());

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      body: tripsAsync.when(
        data: (trips) {
          if (trips.isEmpty) return _buildEmpty();
          final trip = tripIdx < trips.length ? trips[tripIdx] : trips.first;
          final stop = stopIdx < trip.stops.length
              ? trip.stops[stopIdx]
              : trip.stops.last;
          final prevStop = stopIdx > 0 ? trip.stops[stopIdx - 1] : null;

          return SafeArea(
            child: ListView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                // BLOCK 1: Route Info (line number, destination, time, delay)
                _RouteInfoBlock(
                  trip: trip,
                  stop: stop,
                  now: _now,
                  tripFinished: _tripFinished,
                ),
                const SizedBox(height: 12),

                // BLOCK 2: Distance to next stop + transfers waiting
                _DistanceAndTransfersBlock(
                  stop: stop,
                  distMeters: _distToCurrentStop,
                  gpsActive: _gpsActive,
                  gpsError: gpsError,
                  arrived: _arrivedStops.contains(stopIdx),
                  showingConfirmation: _showingConfirmation,
                  tripFinished: _tripFinished,
                  onRetryGps: () {
                    final svc = ref.read(locationServiceProvider);
                    svc.stop();
                    svc.startTracking();
                  },
                ),
                const SizedBox(height: 12),

                // BLOCK 3: Upcoming stops timeline
                _RouteTimeline(
                  trip: trip,
                  currentIdx: stopIdx,
                  arrivedStops: _arrivedStops,
                  tripFinished: _tripFinished,
                ),

                if (_tripFinished) ...[
                  const SizedBox(height: 16),
                  _NextTripCard(
                    trips: trips,
                    currentTripIdx: tripIdx,
                    now: _now,
                    onLoadNext: _loadNextTrip,
                    onReset: _resetTrip,
                  ),
                ],

                const SizedBox(height: 16),

                // Quick Actions with icons
                _QuickActions(
                  onDelay: () => _sendQuick('Zpoždění nahlášeno.'),
                  onBlock: () => _sendQuick('Blokace trasy nahlášena.'),
                  onDispatch: () => _sendQuick('Kontakt dispečink odeslán.'),
                  onMap: widget.onGoToMap,
                ),
              ],
            ),
          );
        },
        loading: () => const Center(
            child: CircularProgressIndicator(
                color: Color(0xFF3B82F6), strokeWidth: 2)),
        error: (e, _) => Center(
            child: Text('$e',
                style: const TextStyle(color: Color(0xFFEF4444)))),
      ),
    );
  }

  void _sendQuick(String msg) {
    ref.read(messagesProvider.notifier).sendMessage(
          category: MessageCategory.other,
          body: msg,
        );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1E1E1E),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.schedule_rounded,
              size: 32, color: Colors.white.withValues(alpha: 0.2)),
          const SizedBox(height: 16),
          const Text('Žádné jízdy',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFE5E7EB))),
          const SizedBox(height: 24),
          TextButton(
              onPressed: widget.onGoToTimetable,
              child: const Text('Otevřít jízdní řád')),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
//  BLOCK 1: Route Info — line number, destination, time, delay
// ═══════════════════════════════════════════════════════════════

class _RouteInfoBlock extends StatelessWidget {
  final Trip trip;
  final TripStop stop;
  final DateTime now;
  final bool tripFinished;

  const _RouteInfoBlock({
    required this.trip,
    required this.stop,
    required this.now,
    required this.tripFinished,
  });

  @override
  Widget build(BuildContext context) {
    if (tripFinished) {
      return _card(
        borderColor: const Color(0xFF059669),
        child: const Column(
          children: [
            Icon(Icons.check_circle_rounded,
                size: 40, color: Color(0xFF10B981)),
            SizedBox(height: 8),
            Text('Jízda dokončena',
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF10B981))),
          ],
        ),
      );
    }

    // Calculate delay/ahead
    final depTime = stop.departureTime ?? stop.arrivalTime;
    String delayText = '';
    bool isAhead = false; // ahead = nadjeti (early) = červené
    bool isDelayed = false;

    if (depTime != null) {
      final diff = depTime.difference(now);
      if (diff.isNegative) {
        // We're past departure time = delayed (zpoždění)
        isDelayed = true;
        final a = diff.abs();
        delayText = '+${a.inMinutes}:${(a.inSeconds % 60).toString().padLeft(2, '0')}';
      } else if (diff.inSeconds > 0) {
        // We're ahead of schedule (nadjeti)
        isAhead = true;
        delayText = '-${diff.inMinutes}:${(diff.inSeconds % 60).toString().padLeft(2, '0')}';
      }
    }

    final timeString = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    return _card(
      borderColor: const Color(0xFF3B82F6),
      child: Column(
        children: [
          // Top row: Route info & current time
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Left: Route number -> destination
              Row(
                children: [
                  Text(trip.lineNumber,
                      style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF3B82F6))),
                  const SizedBox(width: 8),
                  const Icon(Icons.arrow_forward, size: 24, color: Color(0xFF6B7280)),
                  const SizedBox(width: 8),
                  Text(trip.endStop,
                      style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFE5E7EB))),
                ],
              ),
              // Right: Current time
              Text(timeString,
                  style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFE5E7EB),
                      fontFeatures: [FontFeature.tabularFigures()])),
            ],
          ),
          
          if (delayText.isNotEmpty) ...[
            const SizedBox(height: 12),
            // Center: Delay/ahead indicator
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  isAhead ? 'Nadjeti: ' : 'Zpoždění: ',
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF9CA3AF)),
                ),
                Text(
                  delayText,
                  style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: isAhead ? const Color(0xFFEF4444) : const Color(0xFFE5E7EB),
                      fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
//  BLOCK 2: Distance to next stop + transfers waiting
// ═══════════════════════════════════════════════════════════════

class _DistanceAndTransfersBlock extends StatelessWidget {
  final TripStop stop;
  final double? distMeters;
  final bool gpsActive;
  final String? gpsError;
  final bool arrived;
  final bool showingConfirmation;
  final bool tripFinished;
  final VoidCallback? onRetryGps;

  const _DistanceAndTransfersBlock({
    required this.stop,
    this.distMeters,
    required this.gpsActive,
    this.gpsError,
    required this.arrived,
    required this.showingConfirmation,
    required this.tripFinished,
    this.onRetryGps,
  });

  @override
  Widget build(BuildContext context) {
    if (tripFinished) return const SizedBox.shrink();

    // ── Showing "Příjezd potvrzen" confirmation ──
    if (showingConfirmation) {
      return _card(
        borderColor: const Color(0xFF059669),
        child: Column(
          children: [
            const Icon(Icons.check_circle_rounded,
                size: 48, color: Color(0xFF10B981)),
            const SizedBox(height: 8),
            const Text(
              'Příjezd potvrzen!',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: Color(0xFF10B981),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              stop.name,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Color(0xFF6B7280),
              ),
            ),
          ],
        ),
      );
    }

    // ── Waiting for GPS ──
    if (!gpsActive) {
      final hasError = gpsError != null;
      return _card(
        borderColor: hasError ? const Color(0xFFEF4444) : const Color(0xFF2A2A2A),
        child: Column(
          children: [
            if (!hasError)
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: Colors.white.withValues(alpha: 0.15),
                ),
              )
            else
              const Icon(Icons.gps_off_rounded,
                  size: 32, color: Color(0xFFEF4444)),
            const SizedBox(height: 12),
            Text(
              gpsError ?? 'Hledám GPS signál...',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: hasError ? const Color(0xFFEF4444) : const Color(0xFF6B7280),
              ),
            ),
            if (hasError && onRetryGps != null) ...[
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: onRetryGps,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Zkusit znovu'),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF3B82F6),
                ),
              ),
            ],
          ],
        ),
      );
    }

    // ── GPS active but no distance data (stop missing coordinates) ──
    if (distMeters == null) {
      return _card(
        borderColor: const Color(0xFF059669),
        child: Column(
          children: [
            const Icon(Icons.gps_fixed_rounded,
                size: 32, color: Color(0xFF10B981)),
            const SizedBox(height: 8),
            const Text(
              'GPS aktivní',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Color(0xFF10B981),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Zastávka: ${stop.name}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Color(0xFF9CA3AF),
              ),
            ),
          ],
        ),
      );
    }

    // ── Active tracking — show distance and transfers ──
    final dist = distMeters!;
    final distText = '${dist.round()} m';
    final isClose = dist <= _arrivalRadius;
    final color = isClose ? const Color(0xFF10B981) : const Color(0xFF3B82F6);

    return _card(
      borderColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Distance to next stop
          Row(
            children: [
              const Text('Příští zastávka: ',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF9CA3AF))),
              Text(distText,
                  style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      color: color,
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ],
          ),
          const SizedBox(height: 4),
          Text(stop.name,
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFD1D5DB))),

          // Transfers - show in GREEN when present
          if (stop.transfers.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF059669).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: const Color(0xFF10B981).withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.transfer_within_a_station,
                          size: 20, color: Color(0xFF10B981)),
                      const SizedBox(width: 8),
                      Text(
                        'Čeká se ${stop.transfers.length} přestup${stop.transfers.length == 1 ? '' : stop.transfers.length < 5 ? 'y' : 'ů'}',
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF10B981)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...stop.transfers.map((t) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                  color: const Color(0xFF10B981),
                                  borderRadius: BorderRadius.circular(6)),
                              child: Text('Linka ${t.lineNumber}',
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF0A0A0A))),
                            ),
                            const SizedBox(width: 8),
                            Text('do ${t.waitUntilFormatted}',
                                style: const TextStyle(
                                    fontSize: 13,
                                    color: Color(0xFF10B981),
                                    fontWeight: FontWeight.w600)),
                          ],
                        ),
                      )),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
//  QUICK ACTIONS — rectangular buttons with icons
// ═══════════════════════════════════════════════════════════════

class _QuickActions extends StatelessWidget {
  final VoidCallback onDelay;
  final VoidCallback onBlock;
  final VoidCallback onDispatch;
  final VoidCallback onMap;

  const _QuickActions({
    required this.onDelay,
    required this.onBlock,
    required this.onDispatch,
    required this.onMap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Rychlé akce',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF6B7280),
                letterSpacing: 0.5)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
                child: _ActionBtn(
                    icon: Icons.schedule,
                    label: 'Nahlásit zpoždění',
                    onTap: onDelay)),
            const SizedBox(width: 8),
            Expanded(
                child: _ActionBtn(
                    icon: Icons.block,
                    label: 'Blokace trasy',
                    onTap: onBlock)),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
                child: _ActionBtn(
                    icon: Icons.headset_mic,
                    label: 'Kontakt dispečink',
                    onTap: onDispatch)),
            const SizedBox(width: 8),
            Expanded(
                child: _ActionBtn(
                    icon: Icons.map,
                    label: 'Zobrazit mapu',
                    onTap: onMap)),
          ],
        ),
      ],
    );
  }
}

class _ActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ActionBtn({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A1A),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFF2A2A2A)),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: const Color(0xFF3B82F6)),
            const SizedBox(width: 8),
            Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFD1D5DB))),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
//  ROUTE TIMELINE — Only upcoming stops (not passed)
// ═══════════════════════════════════════════════════════════════

class _RouteTimeline extends StatelessWidget {
  final Trip trip;
  final int currentIdx;
  final Set<int> arrivedStops;
  final bool tripFinished;

  const _RouteTimeline({
    required this.trip,
    required this.currentIdx,
    required this.arrivedStops,
    required this.tripFinished,
  });

  @override
  Widget build(BuildContext context) {
    final stops = trip.stops;
    if (stops.isEmpty) return const SizedBox.shrink();

    // Filter to only show upcoming stops (from current onwards)
    final upcomingStops = tripFinished 
        ? <TripStop>[]
        : stops.sublist(currentIdx);
    
    if (upcomingStops.isEmpty && !tripFinished) return const SizedBox.shrink();

    return _card(
      borderColor: const Color(0xFF1A1A1A),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Nadcházející zastávky',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF6B7280))),
              const Spacer(),
              Text('${upcomingStops.length} zastávek',
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF6B7280),
                      fontFeatures: [FontFeature.tabularFigures()])),
            ],
          ),
          const SizedBox(height: 12),
          ...upcomingStops.asMap().entries.map((entry) {
            final localIdx = entry.key;
            final s = entry.value;
            final isCurrent = localIdx == 0; // First in upcoming list is current
            final isLast = localIdx == upcomingStops.length - 1;

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 20,
                  child: Column(
                    children: [
                      Container(
                        width: isCurrent ? 12 : 8,
                        height: isCurrent ? 12 : 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isCurrent
                              ? const Color(0xFF3B82F6)
                              : Colors.transparent,
                          border: Border.all(
                              color: isCurrent
                                  ? const Color(0xFF3B82F6)
                                  : const Color(0xFF374151),
                              width: 2),
                        ),
                      ),
                      if (!isLast)
                        Container(
                            width: 2,
                            height: 22,
                            color: const Color(0xFF374151)
                                .withValues(alpha: 0.3)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                            child: Text(s.name,
                                style: TextStyle(
                                    fontSize: isCurrent ? 14 : 13,
                                    fontWeight: isCurrent
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: isCurrent
                                        ? const Color(0xFFF3F4F6)
                                        : const Color(0xFF9CA3AF)))),
                        Text(
                            s.departureFormatted.isNotEmpty
                                ? s.departureFormatted
                                : s.arrivalFormatted,
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: isCurrent
                                    ? const Color(0xFF3B82F6)
                                    : const Color(0xFF6B7280),
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ])),
                        if (s.transfers.isNotEmpty) ...[
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 4, vertical: 1),
                            decoration: BoxDecoration(
                                color: const Color(0xFF10B981)
                                    .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(3)),
                            child: Text('${s.transfers.length}',
                                style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF10B981))),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            );
          }),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
//  NEXT TRIP CARD — countdown to next trip departure
// ═══════════════════════════════════════════════════════════════

class _NextTripCard extends StatelessWidget {
  final List<Trip> trips;
  final int currentTripIdx;
  final DateTime now;
  final VoidCallback onLoadNext;
  final VoidCallback onReset;

  const _NextTripCard({
    required this.trips,
    required this.currentTripIdx,
    required this.now,
    required this.onLoadNext,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    final hasNext = currentTripIdx < trips.length - 1;
    
    if (!hasNext) {
      // No more trips — all done for today
      return _card(
        borderColor: const Color(0xFF059669),
        child: Column(
          children: [
            const Icon(Icons.emoji_events_rounded, size: 40, color: Color(0xFFFBBF24)),
            const SizedBox(height: 8),
            const Text('Všechny spoje dokončeny!',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF10B981))),
            const SizedBox(height: 4),
            Text('${trips.length} z ${trips.length} spojů',
                style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF6B7280))),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: onReset,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 20),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.replay_rounded, size: 16, color: Color(0xFF6B7280)),
                    SizedBox(width: 8),
                    Text('Jet znovu od začátku',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF6B7280))),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Next trip info
    final nextTrip = trips[currentTripIdx + 1];
    final nextDeparture = nextTrip.stops.isNotEmpty ? nextTrip.stops.first.departureTime : null;
    
    // Countdown
    String countdownText = '';
    bool isOverdue = false;
    if (nextDeparture != null) {
      final diff = nextDeparture.difference(now);
      if (diff.isNegative) {
        isOverdue = true;
        final a = diff.abs();
        countdownText = '-${a.inMinutes}:${(a.inSeconds % 60).toString().padLeft(2, '0')}';
      } else {
        final mins = diff.inMinutes;
        final secs = diff.inSeconds % 60;
        countdownText = '$mins:${secs.toString().padLeft(2, '0')}';
      }
    }

    String vehicleIcon;
    switch (nextTrip.vehicleType) {
      case 'tram':
        vehicleIcon = '🚋';
        break;
      case 'trolleybus':
        vehicleIcon = '🚎';
        break;
      default:
        vehicleIcon = '🚌';
    }

    return _card(
      borderColor: const Color(0xFF3B82F6),
      child: Column(
        children: [
          // Header
          const Row(
            children: [
              Icon(Icons.skip_next_rounded, size: 20, color: Color(0xFF3B82F6)),
              SizedBox(width: 8),
              Text('Další spoj',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF3B82F6))),
            ],
          ),
          const SizedBox(height: 12),
          
          // Next trip info
          Row(
            children: [
              // Line badge
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Text(
                  nextTrip.lineNumber,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 20,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(vehicleIcon, style: const TextStyle(fontSize: 14)),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            '${nextTrip.startStop} → ${nextTrip.endStop}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                              color: Color(0xFFE5E7EB),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Odjezd: ${nextTrip.startTime}  •  ${nextTrip.stops.length} zastávek',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          
          // Countdown
          if (countdownText.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
              decoration: BoxDecoration(
                color: isOverdue
                    ? const Color(0xFFEF4444).withValues(alpha: 0.1)
                    : const Color(0xFF3B82F6).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isOverdue
                      ? const Color(0xFFEF4444).withValues(alpha: 0.3)
                      : const Color(0xFF3B82F6).withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    isOverdue ? Icons.warning_rounded : Icons.timer_outlined,
                    size: 20,
                    color: isOverdue ? const Color(0xFFEF4444) : const Color(0xFF3B82F6),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isOverdue ? 'Zpoždění: ' : 'Do odjezdu: ',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isOverdue ? const Color(0xFFEF4444) : const Color(0xFF9CA3AF),
                    ),
                  ),
                  Text(
                    countdownText,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: isOverdue ? const Color(0xFFEF4444) : const Color(0xFF3B82F6),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
          
          const SizedBox(height: 12),
          
          // Load next trip button
          GestureDetector(
            onTap: onLoadNext,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFF3B82F6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.play_arrow_rounded, size: 22, color: Colors.white),
                  SizedBox(width: 8),
                  Text('Načíst další spoj',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
//  SHARED CARD
// ═══════════════════════════════════════════════════════════════

Widget _card({required Color borderColor, required Widget child}) {
  return Container(
    width: double.infinity,
    decoration: BoxDecoration(
      color: const Color(0xFF111111),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: borderColor.withValues(alpha: 0.2)),
    ),
    padding: const EdgeInsets.all(16),
    child: child,
  );
}
