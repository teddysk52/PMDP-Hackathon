import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/providers.dart';
import '../models/models.dart';
import '../theme.dart';

/// Floating emergency quick actions button.
class EmergencyFab extends ConsumerWidget {
  const EmergencyFab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FloatingActionButton(
      heroTag: 'emergency_fab',
      onPressed: () => _showQuickActions(context, ref),
      child: const Icon(Icons.flash_on, size: 28),
    );
  }

  void _showQuickActions(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.flash_on, color: AppTheme.danger, size: 24),
                SizedBox(width: 8),
                Text(
                  'Rychlé akce – stav',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _QuickAction(
              icon: Icons.check_circle,
              label: 'V pořádku',
              color: AppTheme.success,
              onTap: () {
                _sendQuickStatus(ref, 'OK – řidič hlásí normální provoz.', MessageCategory.other);
                Navigator.pop(ctx);
                _showSnackBar(context, 'Stav "OK" zařazen do fronty');
              },
            ),
            const SizedBox(height: 10),
            _QuickAction(
              icon: Icons.help_outline,
              label: 'Potřebuji pomoc',
              color: AppTheme.warning,
              onTap: () {
                _sendQuickStatus(ref, 'POMOC – řidič žádá o pomoc.', MessageCategory.incident);
                Navigator.pop(ctx);
                _showSnackBar(context, 'Stav "Pomoc" zařazen do fronty');
              },
            ),
            const SizedBox(height: 10),
            _QuickAction(
              icon: Icons.block,
              label: 'Trasa blokována',
              color: AppTheme.danger,
              onTap: () {
                _sendQuickStatus(ref, 'BLOKOVÁNO – řidič nemůže pokračovat.', MessageCategory.blocked);
                Navigator.pop(ctx);
                _showSnackBar(context, 'Stav "Blokováno" zařazen do fronty');
              },
            ),
            const SizedBox(height: 10),
            _QuickAction(
              icon: Icons.timer,
              label: 'Zpoždění 5 min',
              color: AppTheme.accent,
              onTap: () {
                _sendQuickStatus(ref, 'Zpoždění ~5 minut.', MessageCategory.delay);
                Navigator.pop(ctx);
                _showSnackBar(context, '"Zpoždění 5 min" zařazeno');
              },
            ),
            const SizedBox(height: 10),
            _QuickAction(
              icon: Icons.timer,
              label: 'Zpoždění 10 min',
              color: AppTheme.accent,
              onTap: () {
                _sendQuickStatus(ref, 'Zpoždění ~10 minut.', MessageCategory.delay);
                Navigator.pop(ctx);
                _showSnackBar(context, '"Zpoždění 10 min" zařazeno');
              },
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  void _sendQuickStatus(WidgetRef ref, String body, MessageCategory cat) {
    final driver = ref.read(currentDriverProvider);
    ref.read(messagesProvider.notifier).sendMessage(
          category: cat,
          body: body,
          senderName: driver?.name ?? 'Driver',
        );
  }

  void _showSnackBar(BuildContext context, String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 22),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }
}
