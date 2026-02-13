import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import '../providers/providers.dart';
import '../models/models.dart';
import '../services/location_service.dart';

// ═══════════════════════════════════════════════════════════════
//  HOME — operational crisis dashboard with REAL GPS walking test
//  Walk to stop → auto-detected via Geolocator.distanceBetween.
//  Arrival radius = 15m. Auto-advance after 1.5s confirmation.
// ═══════════════════════════════════════════════════════════════

const double _arrivalRadius = 15.0;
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
    _gpsActive = true;

    final tripsState = ref.read(tripsProvider);
    final tripIdx = ref.read(activeTripIndexProvider);
    final stopIdx = ref.read(currentStopIndexProvider);

    tripsState.whenData((trips) {
      if (trips.isEmpty) return;
      final trip = tripIdx < trips.length ? trips[tripIdx] : trips.first;
      if (stopIdx >= trip.stops.length) return;

      final currentStop = trip.stops[stopIdx];
      final sLat = currentStop.lat;
      final sLng = currentStop.lng;
      if (sLat == null || sLng == null) return;

      // Use Geolocator.distanceBetween for accurate distance
      final dist = Geolocator.distanceBetween(loc.lat, loc.lng, sLat, sLng);

      setState(() => _distToCurrentStop = dist);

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

  @override
  Widget build(BuildContext context) {
    final tripsAsync = ref.watch(tripsProvider);
    final stopIdx = ref.watch(currentStopIndexProvider);
    final tripIdx = ref.watch(activeTripIndexProvider);

    ref.listen<AsyncValue<DriverLocation>>(driverLocationProvider,
        (_, next) {
      next.whenData(_onGpsUpdate);
    });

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
                // BLOCK 1: Nasledujici odjezd
                _NextDepartureBlock(
                  trip: trip,
                  stop: stop,
                  now: _now,
                  tripFinished: _tripFinished,
                ),
                const SizedBox(height: 12),

                // GPS live distance — large, prominent
                _GpsLiveDistance(
                  stop: stop,
                  distMeters: _distToCurrentStop,
                  gpsActive: _gpsActive,
                  arrived: _arrivedStops.contains(stopIdx),
                  showingConfirmation: _showingConfirmation,
                  tripFinished: _tripFinished,
                ),
                const SizedBox(height: 12),

                // BLOCK 2: Na zastavce + prestupy
                _CurrentStopBlock(
                  stop: stop,
                  arrived: _arrivedStops.contains(stopIdx),
                  tripFinished: _tripFinished,
                ),
                const SizedBox(height: 12),

                // BLOCK 3: Posledni zastavka
                if (prevStop != null && !_tripFinished)
                  _LastStopBlock(
                    stop: prevStop,
                    now: _now,
                    transferCount: prevStop.transfers.length,
                  ),
                if (prevStop != null && !_tripFinished)
                  const SizedBox(height: 12),

                // Route timeline
                _RouteTimeline(
                  trip: trip,
                  currentIdx: stopIdx,
                  arrivedStops: _arrivedStops,
                  tripFinished: _tripFinished,
                ),

                if (_tripFinished) ...[
                  const SizedBox(height: 16),
                  _FinishedCard(onReset: _resetTrip),
                ],

                const SizedBox(height: 16),

                // Quick Actions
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
//  BLOCK 1: Nasledujici odjezd
// ═══════════════════════════════════════════════════════════════

class _NextDepartureBlock extends StatelessWidget {
  final Trip trip;
  final TripStop stop;
  final DateTime now;
  final bool tripFinished;

  const _NextDepartureBlock({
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

    final depTime = stop.departureTime ?? stop.arrivalTime;
    String countdown = '';
    bool isLate = false;

    if (depTime != null) {
      final diff = depTime.difference(now);
      if (diff.isNegative) {
        isLate = true;
        final a = diff.abs();
        countdown =
            '+${a.inMinutes}:${(a.inSeconds % 60).toString().padLeft(2, '0')}';
      } else if (diff.inMinutes < 60) {
        countdown =
            '${diff.inMinutes}:${(diff.inSeconds % 60).toString().padLeft(2, '0')}';
      } else {
        countdown = stop.departureFormatted;
      }
    }

    final accent = isLate ? const Color(0xFFEF4444) : const Color(0xFF3B82F6);

    return _card(
      borderColor: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Následující odjezd',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: accent.withValues(alpha: 0.7),
                  letterSpacing: 0.5)),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        'Odjezd linky ${trip.lineNumber} za',
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFFD1D5DB))),
                    const SizedBox(height: 2),
                    Text(countdown,
                        style: TextStyle(
                            fontSize: 44,
                            fontWeight: FontWeight.w800,
                            color: accent,
                            height: 1.05,
                            fontFeatures: const [
                              FontFeature.tabularFigures()
                            ])),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('Čas: ${stop.departureFormatted}',
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFD1D5DB),
                          fontFeatures: [FontFeature.tabularFigures()])),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text('Směr: ${trip.endStop}',
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF9CA3AF))),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
//  GPS LIVE DISTANCE — large, prominent walking-test block
// ═══════════════════════════════════════════════════════════════

class _GpsLiveDistance extends StatelessWidget {
  final TripStop stop;
  final double? distMeters;
  final bool gpsActive;
  final bool arrived;
  final bool showingConfirmation;
  final bool tripFinished;

  const _GpsLiveDistance({
    required this.stop,
    this.distMeters,
    required this.gpsActive,
    required this.arrived,
    required this.showingConfirmation,
    required this.tripFinished,
  });

  @override
  Widget build(BuildContext context) {
    // ── Trip finished ──
    if (tripFinished) {
      return _card(
        borderColor: const Color(0xFF059669),
        child: Column(
          children: [
            const Icon(Icons.flag_rounded, size: 36, color: Color(0xFF10B981)),
            const SizedBox(height: 8),
            const Text(
              'Konečná zastávka dosažena',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: Color(0xFF10B981),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              stop.name,
              style: const TextStyle(
                fontSize: 14,
                color: Color(0xFF6B7280),
              ),
            ),
          ],
        ),
      );
    }

    // ── Waiting for GPS ──
    if (!gpsActive || distMeters == null) {
      return _card(
        borderColor: const Color(0xFF2A2A2A),
        child: Column(
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: Colors.white.withValues(alpha: 0.15),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Čekám na GPS signál...',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Color(0xFF6B7280),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Povolte přístup k poloze v prohlížeči',
              style: TextStyle(fontSize: 12, color: Color(0xFF4B5563)),
            ),
          ],
        ),
      );
    }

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

    // ── Active tracking — show live distance ──
    final dist = distMeters!;
    final isClose = dist <= _arrivalRadius;
    final isNear = dist <= 50;

    final color = isClose
        ? const Color(0xFF10B981)
        : isNear
            ? const Color(0xFFF59E0B)
            : const Color(0xFF3B82F6);

    final distText = dist < 1000
        ? '${dist.round()} m'
        : '${(dist / 1000).toStringAsFixed(1)} km';

    final statusText = isClose
        ? 'Jste na zastávce'
        : isNear
            ? 'Přibližujete se...'
            : 'Směr: ${stop.name}';

    return _card(
      borderColor: color,
      child: Column(
        children: [
          // Target stop name
          Text(
            'Aktuální zastávka: ${stop.name}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF9CA3AF),
            ),
          ),
          const SizedBox(height: 8),

          // Big distance number
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Icon(
                isClose
                    ? Icons.check_rounded
                    : Icons.navigation_rounded,
                size: 28,
                color: color,
              ),
              const SizedBox(width: 12),
              Text(
                distText,
                style: TextStyle(
                  fontSize: 56,
                  fontWeight: FontWeight.w900,
                  color: color,
                  height: 1.0,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Status text
          Text(
            statusText,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: color.withValues(alpha: 0.8),
            ),
          ),

          // Accuracy hint
          const SizedBox(height: 4),
          Text(
            'Přesnost GPS: ±3 m • Poloměr příjezdu: ${_arrivalRadius.round()} m',
            style: const TextStyle(fontSize: 11, color: Color(0xFF4B5563)),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
//  BLOCK 2: Na zastavce + Status prestupu
// ═══════════════════════════════════════════════════════════════

class _CurrentStopBlock extends StatelessWidget {
  final TripStop stop;
  final bool arrived;
  final bool tripFinished;

  const _CurrentStopBlock({
    required this.stop,
    required this.arrived,
    required this.tripFinished,
  });

  @override
  Widget build(BuildContext context) {
    if (tripFinished) return const SizedBox.shrink();

    final borderColor =
        arrived ? const Color(0xFF059669) : const Color(0xFF2A2A2A);

    return _card(
      borderColor: borderColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (arrived)
                Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFF10B981),
                  ),
                ),
              Text('Na zastávce: ${stop.name}',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: arrived
                          ? const Color(0xFF10B981)
                          : const Color(0xFFE5E7EB))),
            ],
          ),
          const SizedBox(height: 10),
          const Text('Status přestupů:',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF6B7280))),
          const SizedBox(height: 4),
          if (stop.transfers.isEmpty)
            const Text('Žádný přípoj',
                style: TextStyle(
                    fontSize: 14, color: Color(0xFF9CA3AF)))
          else
            ...stop.transfers.map((t) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B)
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(4)),
                        child: Text('Linka ${t.lineNumber}',
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFF59E0B))),
                      ),
                      const SizedBox(width: 8),
                      Text(
                          'do ${t.waitUntilFormatted}',
                          style: const TextStyle(
                              fontSize: 13, color: Color(0xFFD1D5DB))),
                      if (t.maxWaitMinutes > 0) ...[
                        const SizedBox(width: 6),
                        Text('(čekat ${t.maxWaitMinutes} min)',
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFEF4444))),
                      ],
                    ],
                  ),
                )),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
//  BLOCK 3: Posledni zastavka
// ═══════════════════════════════════════════════════════════════

class _LastStopBlock extends StatelessWidget {
  final TripStop stop;
  final DateTime now;
  final int transferCount;

  const _LastStopBlock({
    required this.stop,
    required this.now,
    required this.transferCount,
  });

  @override
  Widget build(BuildContext context) {
    String delay = '';
    if (stop.departureTime != null) {
      final diff = now.difference(stop.departureTime!);
      if (diff.isNegative) {
        final a = diff.abs();
        delay = '-${a.inMinutes}:${(a.inSeconds % 60).toString().padLeft(2, '0')}';
      } else {
        delay = '+${diff.inMinutes}:${(diff.inSeconds % 60).toString().padLeft(2, '0')}';
      }
    }

    return _card(
      borderColor: const Color(0xFF2A2A2A),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Poslední zastávka',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF6B7280),
                  letterSpacing: 0.5)),
          const SizedBox(height: 6),
          Text(stop.name,
              style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFE5E7EB))),
          const SizedBox(height: 6),
          Row(
            children: [
              if (stop.departureFormatted.isNotEmpty)
                Text('Odjezd: ${stop.departureFormatted}',
                    style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF9CA3AF),
                        fontFeatures: [FontFeature.tabularFigures()])),
              if (delay.isNotEmpty) ...[
                const SizedBox(width: 12),
                Text('Zpoždění: $delay',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: delay.startsWith('+')
                            ? const Color(0xFFEF4444)
                            : const Color(0xFF10B981),
                        fontFeatures: const [FontFeature.tabularFigures()])),
              ],
            ],
          ),
          if (transferCount > 0) ...[
            const SizedBox(height: 4),
            Text('$transferCount p\u0159\u00edpoj${transferCount == 1 ? '' : transferCount < 5 ? 'e' : '\u016f'}',
                style: const TextStyle(
                    fontSize: 12, color: Color(0xFFF59E0B))),
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
//  QUICK ACTIONS — rectangular buttons, no FAB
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
                    label: 'Nahlásit zpoždění', onTap: onDelay)),
            const SizedBox(width: 8),
            Expanded(
                child:
                    _ActionBtn(label: 'Blokace trasy', onTap: onBlock)),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
                child: _ActionBtn(
                    label: 'Kontakt dispečink', onTap: onDispatch)),
            const SizedBox(width: 8),
            Expanded(
                child: _ActionBtn(label: 'Zobrazit mapu', onTap: onMap)),
          ],
        ),
      ],
    );
  }
}

class _ActionBtn extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _ActionBtn({required this.label, required this.onTap});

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
        child: Text(label,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Color(0xFFD1D5DB))),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
//  ROUTE TIMELINE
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

    return _card(
      borderColor: const Color(0xFF1A1A1A),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Trasa',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF6B7280))),
              const Spacer(),
              Text(
                  tripFinished
                      ? '${stops.length}/${stops.length}'
                      : '${currentIdx + 1}/${stops.length}',
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF6B7280),
                      fontFeatures: [FontFeature.tabularFigures()])),
            ],
          ),
          const SizedBox(height: 12),
          ...List.generate(stops.length, (i) {
            final s = stops[i];
            final passed =
                tripFinished || arrivedStops.contains(i) || i < currentIdx;
            final current = !tripFinished && i == currentIdx;
            final isLast = i == stops.length - 1;

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 20,
                  child: Column(
                    children: [
                      Container(
                        width: current ? 12 : 8,
                        height: current ? 12 : 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: current
                              ? const Color(0xFF3B82F6)
                              : passed
                                  ? const Color(0xFF059669)
                                  : Colors.transparent,
                          border: Border.all(
                              color: current
                                  ? const Color(0xFF3B82F6)
                                  : passed
                                      ? const Color(0xFF059669)
                                      : const Color(0xFF374151),
                              width: 2),
                        ),
                      ),
                      if (!isLast)
                        Container(
                            width: 2,
                            height: 22,
                            color: passed
                                ? const Color(0xFF059669)
                                    .withValues(alpha: 0.4)
                                : const Color(0xFF374151)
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
                                    fontSize: current ? 14 : 13,
                                    fontWeight: current
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: passed
                                        ? const Color(0xFF059669)
                                        : current
                                            ? const Color(0xFFF3F4F6)
                                            : const Color(0xFF9CA3AF)))),
                        Text(
                            s.departureFormatted.isNotEmpty
                                ? s.departureFormatted
                                : s.arrivalFormatted,
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: passed
                                    ? const Color(0xFF059669)
                                        .withValues(alpha: 0.7)
                                    : current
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
                                color: const Color(0xFFF59E0B)
                                    .withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(3)),
                            child: Text('${s.transfers.length}',
                                style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFF59E0B))),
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
//  TRIP FINISHED
// ═══════════════════════════════════════════════════════════════

class _FinishedCard extends StatelessWidget {
  final VoidCallback onReset;
  const _FinishedCard({required this.onReset});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onReset,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.replay_rounded,
                size: 16, color: Color(0xFF6B7280)),
            SizedBox(width: 8),
            Text('Začít znovu',
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF6B7280))),
          ],
        ),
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
