import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/providers.dart';
import '../models/models.dart';
import '../widgets/blackout_header.dart';

class AppShell extends ConsumerStatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onTabChanged;
  final List<Widget> children;

  const AppShell({
    super.key,
    required this.currentIndex,
    required this.onTabChanged,
    required this.children,
  });

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _lastInboxCount = 0;
  bool _overlayVisible = false;
  final List<DispatchMessage> _pendingAlerts = [];

  @override
  Widget build(BuildContext context) {
    final messagesAsync = ref.watch(messagesProvider);
    int inboxCount = 0;
    List<DispatchMessage> allMessages = [];
    messagesAsync.whenData((msgs) {
      allMessages = msgs;
      inboxCount = msgs.where((m) => m.state == MessageState.inbox).length;
    });

    if (inboxCount > _lastInboxCount && _lastInboxCount > 0) {
      final newMessages = allMessages
          .where((m) => m.state == MessageState.inbox)
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      final diff = inboxCount - _lastInboxCount;
      final latest = newMessages.take(diff).toList();
      _pendingAlerts.addAll(latest);

      if (!_overlayVisible && _pendingAlerts.isNotEmpty) {
        _overlayVisible = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _showNextAlert();
        });
      }
    }
    _lastInboxCount = inboxCount;

    return Scaffold(
      backgroundColor: const Color(0xFF0D0D0D),
      body: Column(
        children: [
          const BlackoutHeader(),
          Expanded(
            child: IndexedStack(
              index: widget.currentIndex,
              children: widget.children,
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF111111),
          border: Border(
            top: BorderSide(
              color: Colors.white.withValues(alpha: 0.06),
              width: 1,
            ),
          ),
        ),
        child: BottomNavigationBar(
          currentIndex: widget.currentIndex,
          onTap: widget.onTabChanged,
          backgroundColor: Colors.transparent,
          elevation: 0,
          type: BottomNavigationBarType.fixed,
          selectedItemColor: const Color(0xFF3B82F6),
          unselectedItemColor: const Color(0xFF4B5563),
          selectedFontSize: 11,
          unselectedFontSize: 11,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600),
          items: [
            const BottomNavigationBarItem(
              icon: Icon(Icons.dashboard_rounded),
              label: 'Přehled',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.schedule_rounded),
              label: 'Jízdní řád',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.map_outlined),
              label: 'Mapa',
            ),
            BottomNavigationBarItem(
              icon: Badge(
                isLabelVisible: inboxCount > 0,
                label: Text(
                  '$inboxCount',
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
                ),
                child: const Icon(Icons.message_outlined),
              ),
              label: 'Zprávy',
            ),
          ],
        ),
      ),
    );
  }

  void _showNextAlert() {
    if (_pendingAlerts.isEmpty || !mounted) {
      _overlayVisible = false;
      return;
    }
    final msg = _pendingAlerts.removeAt(0);
    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black87,
      builder: (ctx) => _DispatchAlertDialog(message: msg),
    ).then((_) {
      if (_pendingAlerts.isNotEmpty && mounted) {
        _showNextAlert();
      } else {
        _overlayVisible = false;
      }
    });
  }
}

class _DispatchAlertDialog extends StatelessWidget {
  final DispatchMessage message;

  const _DispatchAlertDialog({required this.message});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      backgroundColor: const Color(0xFF1A1A2E),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.campaign_rounded, color: Color(0xFFE53935), size: 26),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'DISPEČINK',
                    style: TextStyle(
                      color: Color(0xFFE53935),
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                Text(
                  '${message.createdAt.hour.toString().padLeft(2, '0')}:${message.createdAt.minute.toString().padLeft(2, '0')}',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF9E9E9E)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              message.senderName,
              style: const TextStyle(fontSize: 13, color: Color(0xFF9E9E9E)),
            ),
            const Divider(color: Color(0xFF333355), height: 28),
            Text(
              message.body,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
            if (message.stopName != null && message.stopName!.isNotEmpty) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  const Icon(Icons.place, color: Color(0xFF9E9E9E), size: 15),
                  const SizedBox(width: 4),
                  Text(
                    message.stopName!,
                    style: const TextStyle(fontSize: 13, color: Color(0xFF9E9E9E)),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFE53935),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: const Text('OK — Beru na vědomí', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
