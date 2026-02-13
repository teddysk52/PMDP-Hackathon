import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'providers/providers.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'screens/timetable/timetable_screen.dart';
import 'screens/messages/messages_screen.dart';
import 'screens/transfer/transfer_screen.dart';
import 'screens/map_screen.dart';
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

  @override
  Widget build(BuildContext context) {
    final driver = ref.watch(currentDriverProvider);

    if (driver == null) {
      return const LoginScreen();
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
