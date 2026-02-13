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

          return SafeArea(
            child: ListView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                // ── BLOCK 1: Line header + time + delay ──
                _LineHeaderBlock(
                  trip: trip,
                  stop: stop,
                  now: _now,
                  tripFinished: _tripFinished,
                ),
                const SizedBox(height: 12),

                // ── BLOCK 2: GPS distance + transfers ──
                _GpsDistanceBlock(
                  stop: stop,
                  distMeters: _distToCurrentStop,
                  gpsActive: _gpsActive,
                  arrived: _arrivedStops.contains(stopIdx),
                  showingConfirmation: _showingConfirmation,
                  tripFinished: _tripFinished,
                ),
                const SizedBox(height: 12),

                // ── BLOCK 3: Remaining route only ──
                _RemainingRouteBlock(
                  trip: trip,
                  currentIdx: stopIdx,
                  tripFinished: _tripFinished,
                ),

                if (_tripFinished) ...[
                  const SizedBox(height: 16),
                  _FinishedCard(onReset: _resetTrip),
                ],

                const SizedBox(height: 16),

                // ── Quick actions with icons ──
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
//  BLOCK 1: Line header — "16 → Ebat" + live clock + delay
// ═══════════════════════════════════════════════════════════════

class _LineHeaderBlock extends StatelessWidget {
  final Trip trip;
  final TripStop stop;
  final DateTime now;
  final bool tripFinished;

  const _LineHeaderBlock({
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
            Text('Jízda dokon\u010dena',
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF10B981))),
          ],
        ),
      );
    }

    // Current time HH:MM:SS
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';

    // Delay calculation
    final depTime = stop.departureTime ?? stop.arrivalTime;
    String delayText = '';
    bool isAhead = false; // ahead of schedule = red

    if (depTime != null) {
      final diff = now.difference(depTime); // positive = late, negative = ahead
      if (diff.isNegative) {
        // We are ahead of schedule (early)
        isAhead = true;
        final a = diff.abs();
        delayText =
            'Nádjetí: ${a.inMinutes}:${(a.inSeconds % 60).toString().padLeft(2, '0')}';
      } else if (diff.inSeconds > 0) {
        // We are late
        delayText =
            'Zpoždění: +${diff.inMinutes}:${(diff.inSeconds % 60).toString().padLeft(2, '0')}';
      } else {
        delayText = 'Na \u010dase';
      }
    }

    return _card(
      borderColor: const Color(0xFF2A2A2A),
      child: Column(
        children: [
          // Top row: line → end stop   |   HH:MM:SS
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Line badge
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF3B82F6).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  trip.lineNumber,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF3B82F6),
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              const Icon(Icons.arrow_forward_rounded,
                  size: 18, color: Color(0xFF6B7280)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  trip.endStop,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFE5E7EB),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              // Live clock
              Text(
                timeStr,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFD1D5DB),
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Delay / advance — centered
          if (delayText.isNotEmpty)
            Text(
              delayText,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.w800,
                color: isAhead
                    ? const Color(0xFFEF4444) // ahead = red
                    : const Color(0xFFE5E7EB), // late = white
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
//  BLOCK 2: GPS distance + transfers when arrived
// ═══════════════════════════════════════════════════════════════

class _GpsDistanceBlock extends StatelessWidget {
  final TripStop stop;
  final double? distMeters;
  final bool gpsActive;
  final bool arrived;
  final bool showingConfirmation;
  final bool tripFinished;

  const _GpsDistanceBlock({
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
              'Kone\u010dná zastávka dosažena',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: Color(0xFF10B981),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              stop.name,
              style: const TextStyle(fontSize: 14, color: Color(0xFF6B7280)),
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
              '\u010cekám na GPS signál...',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF6B7280)),
            ),
            const SizedBox(height: 4),
            const Text(
              'Povolte p\u0159ístup k poloze v prohlíže\u010di',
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
              'P\u0159íjezd potvrzen!',
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF10B981)),
            ),
            const SizedBox(height: 4),
            Text(
              stop.name,
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF6B7280)),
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

    return _card(
      borderColor: color,
      child: Column(
        children: [
          // Next stop name
          Text(
            'P\u0159íští zastávka: ${stop.name}',
            style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Color(0xFF9CA3AF)),
          ),
          const SizedBox(height: 8),

          // Big distance
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Icon(
                isClose ? Icons.check_rounded : Icons.navigation_rounded,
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

          // Status
          Text(
            isClose
                ? 'Jste na zastávce'
                : isNear
                    ? 'P\u0159ibližujete se...'
                    : 'Sm\u011br: ${stop.name}',
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: color.withValues(alpha: 0.8)),
          ),

          // Transfers info (green) when at stop
          if (stop.transfers.isNotEmpty && (arrived || isClose)) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  Text(
                    'P\u0159estupy (${stop.transfers.length})',
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF10B981)),
                  ),
                  const SizedBox(height: 6),
                  ...stop.transfers.map((t) => Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                  color: const Color(0xFFF59E0B)
                                      .withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(4)),
                              child: Text('Linka ${t.lineNumber}',
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFFF59E0B))),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '\u010dekat ${t.maxWaitMinutes} min',
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF10B981)),
                            ),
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
//  BLOCK 3: Remaining route — only future stops
// ═══════════════════════════════════════════════════════════════

class _RemainingRouteBlock extends StatelessWidget {
  final Trip trip;
  final int currentIdx;
  final bool tripFinished;

  const _RemainingRouteBlock({
    required this.trip,
    required this.currentIdx,
    required this.tripFinished,
  });

  @override
  Widget build(BuildContext context) {
    if (tripFinished) return const SizedBox.shrink();

    final stops = trip.stops;
    if (stops.isEmpty) return const SizedBox.shrink();

    // Only remaining stops (current + future)
    final remaining = <int>[];
    for (int i = currentIdx; i < stops.length; i++) {
      remaining.add(i);
    }
    if (remaining.isEmpty) return const SizedBox.shrink();

    final totalRemaining = remaining.length;

    return _card(
      borderColor: const Color(0xFF1A1A1A),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Zbývající trasa',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF6B7280))),
              const Spacer(),
              Text('$totalRemaining zastávek',
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF6B7280),
                      fontFeatures: [FontFeature.tabularFigures()])),
            ],
          ),
          const SizedBox(height: 12),
          ...List.generate(remaining.length, (ri) {
            final i = remaining[ri];
            final s = stops[i];
            final isCurrent = i == currentIdx;
            final isLast = ri == remaining.length - 1;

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
//  QUICK ACTIONS — with material icons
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
                    icon: Icons.schedule_rounded,
                    label: 'Nahlásit zpoždění',
                    onTap: onDelay)),
            const SizedBox(width: 8),
            Expanded(
                child: _ActionBtn(
                    icon: Icons.report_problem_rounded,
                    label: 'Blokace trasy',
                    onTap: onBlock)),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
                child: _ActionBtn(
                    icon: Icons.headset_mic_rounded,
                    label: 'Kontakt dispe\u010dink',
                    onTap: onDispatch)),
            const SizedBox(width: 8),
            Expanded(
                child: _ActionBtn(
                    icon: Icons.map_rounded,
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
  const _ActionBtn(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A1A),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFF2A2A2A)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: const Color(0xFF6B7280)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFD1D5DB))),
            ),
          ],
        ),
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
