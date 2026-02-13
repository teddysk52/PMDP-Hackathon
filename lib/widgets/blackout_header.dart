import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/providers.dart';
import '../theme.dart';
import 'package:intl/intl.dart';

/// Persistent header showing BLACKOUT MODE status, last sync, and driver info.
class BlackoutHeader extends ConsumerWidget {
  const BlackoutHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final driver = ref.watch(currentDriverProvider);
    final lastSync = ref.watch(lastSyncProvider);

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppTheme.blackoutBanner,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            const Icon(Icons.warning_amber_rounded,
                color: Colors.white, size: 20),
            const SizedBox(width: 8),
            const Text(
              'BLACKOUT REŽIM: AKTIVNÍ',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            const Spacer(),
            if (lastSync != null)
              Text(
                'Sync: ${DateFormat('HH:mm').format(lastSync)}',
                style: const TextStyle(color: Colors.white70, fontSize: 11),
              ),
            if (driver != null) ...[
              const SizedBox(width: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  driver.id,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
