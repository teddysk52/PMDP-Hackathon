import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/providers.dart';
import '../../models/models.dart';
import '../../theme.dart';
import 'trip_detail_screen.dart';

class TimetableScreen extends ConsumerWidget {
  const TimetableScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tripsAsync = ref.watch(tripsProvider);
    final activeTripIdx = ref.watch(activeTripIndexProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      body: tripsAsync.when(
        data: (trips) {
          if (trips.isEmpty) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.schedule_rounded, size: 48, color: Color(0xFF374151)),
                  SizedBox(height: 16),
                  Text('Žádné spoje v jízdním řádu',
                      style: TextStyle(fontSize: 18, color: Color(0xFF6B7280))),
                  SizedBox(height: 8),
                  Text('Čekám na synchronizaci ze serveru...',
                      style: TextStyle(fontSize: 14, color: Color(0xFF4B5563))),
                ],
              ),
            );
          }

          return SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      const Text(
                        'Jízdní řád',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFF3F4F6),
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF3B82F6).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${trips.length} spojů',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF3B82F6),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Active trip indicator
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'Aktuální spoj: ${trips[activeTripIdx].lineNumber} ${trips[activeTripIdx].direction}',
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF10B981),
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 8),
                // Trip list
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                    itemCount: trips.length,
                    itemBuilder: (context, index) {
                      final trip = trips[index];
                      final isActive = index == activeTripIdx;
                      final isDone = index < activeTripIdx;
                      return _TripListItem(
                        trip: trip,
                        index: index,
                        isActive: isActive,
                        isDone: isDone,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => TripDetailScreen(trip: trip),
                            ),
                          );
                        },
                        onSetActive: () {
                          ref.read(activeTripIndexProvider.notifier).state = index;
                          ref.read(currentStopIndexProvider.notifier).state = 0;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Spoj ${trip.lineNumber} ${trip.direction} nastaven jako aktuální',
                              ),
                              backgroundColor: const Color(0xFF059669),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
        loading: () => const Center(
          child: CircularProgressIndicator(
            color: Color(0xFF3B82F6),
            strokeWidth: 2,
          ),
        ),
        error: (e, _) => Center(
          child: Text('$e', style: const TextStyle(color: Color(0xFFEF4444))),
        ),
      ),
    );
  }
}

// ─── Trip list item ───────────────────────────────────────

class _TripListItem extends StatelessWidget {
  final Trip trip;
  final int index;
  final bool isActive;
  final bool isDone;
  final VoidCallback onTap;
  final VoidCallback onSetActive;

  const _TripListItem({
    required this.trip,
    required this.index,
    required this.isActive,
    required this.isDone,
    required this.onTap,
    required this.onSetActive,
  });

  @override
  Widget build(BuildContext context) {
    String vehicleIcon;
    switch (trip.vehicleType) {
      case 'tram':
        vehicleIcon = '🚋';
        break;
      case 'trolleybus':
        vehicleIcon = '🚎';
        break;
      default:
        vehicleIcon = '🚌';
    }

    final borderColor = isActive
        ? const Color(0xFF3B82F6)
        : isDone
            ? const Color(0xFF059669)
            : const Color(0xFF1F1F1F);

    final bgColor = isActive
        ? const Color(0xFF3B82F6).withValues(alpha: 0.08)
        : isDone
            ? const Color(0xFF059669).withValues(alpha: 0.05)
            : const Color(0xFF111111);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: borderColor.withValues(alpha: isActive ? 0.5 : 0.2),
            width: isActive ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            // Order number
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDone
                    ? const Color(0xFF059669).withValues(alpha: 0.2)
                    : isActive
                        ? const Color(0xFF3B82F6).withValues(alpha: 0.2)
                        : const Color(0xFF1F1F1F),
              ),
              alignment: Alignment.center,
              child: isDone
                  ? const Icon(Icons.check, size: 16, color: Color(0xFF10B981))
                  : Text(
                      '${index + 1}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isActive
                            ? const Color(0xFF3B82F6)
                            : const Color(0xFF6B7280),
                      ),
                    ),
            ),
            const SizedBox(width: 10),
            // Line badge
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: isActive
                    ? const Color(0xFF3B82F6)
                    : isDone
                        ? const Color(0xFF374151)
                        : const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Text(
                trip.lineNumber,
                style: TextStyle(
                  color: isDone ? const Color(0xFF6B7280) : Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                ),
              ),
            ),
            const SizedBox(width: 12),
            // Trip info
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
                          '${trip.startStop} → ${trip.endStop}',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: isDone
                                ? const Color(0xFF6B7280)
                                : const Color(0xFFE5E7EB),
                            decoration: isDone ? TextDecoration.lineThrough : null,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        '${trip.startTime} → ${trip.endTime}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: isDone
                              ? const Color(0xFF4B5563)
                              : isActive
                                  ? const Color(0xFF3B82F6)
                                  : const Color(0xFF9CA3AF),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${trip.stops.length} zast.',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF4B5563),
                        ),
                      ),
                      if (isActive) ...[
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF3B82F6),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'AKTIVNÍ',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            // Set active button (only for non-active trips)
            if (!isActive)
              IconButton(
                onPressed: onSetActive,
                icon: Icon(
                  Icons.play_circle_outline,
                  color: isDone
                      ? const Color(0xFF4B5563)
                      : const Color(0xFF3B82F6),
                  size: 28,
                ),
                tooltip: 'Nastavit jako aktuální spoj',
              ),
          ],
        ),
      ),
    );
  }
}
