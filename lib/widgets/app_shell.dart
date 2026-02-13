import 'package:flutter/material.dart';
import '../widgets/blackout_header.dart';

/// Shell widget — minimal bottom nav, blackout header, no FAB clutter.
class AppShell extends StatefulWidget {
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
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  @override
  Widget build(BuildContext context) {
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
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.dashboard_rounded),
              label: 'Přehled',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.schedule_rounded),
              label: 'Jízdní řád',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.map_outlined),
              label: 'Mapa',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.message_outlined),
              label: 'Zprávy',
            ),
          ],
        ),
      ),
    );
  }
}
