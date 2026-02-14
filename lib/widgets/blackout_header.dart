import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/providers.dart';
import '../theme.dart';
import 'package:intl/intl.dart';

/// Persistent header showing BLACKOUT MODE status, last sync, and driver info.
class BlackoutHeader extends ConsumerWidget {
  const BlackoutHeader({super.key});

  void _showLogoutDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: const Text(
          'Odhlásit se?',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'Opravdu se chcete odhlásit? Budete muset znovu načíst jízdní řády.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Zrušit'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await ref.read(currentDriverProvider.notifier).logout();
              // Clear trips and force re-fetch from server
              ref.invalidate(tripsProvider);
            },
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            child: const Text('Odhlásit'),
          ),
        ],
      ),
    );
  }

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
              GestureDetector(
                onTap: () => _showLogoutDialog(context, ref),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        driver.id,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.logout,
                        color: Colors.white,
                        size: 14,
                      ),
                    ],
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
