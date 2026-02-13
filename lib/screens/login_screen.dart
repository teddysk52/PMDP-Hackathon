import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/providers.dart';
import '../theme.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _loading = false;
  String? _error;

  Future<void> _handleNfcScan() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final success = await ref.read(currentDriverProvider.notifier).nfcLogin();
    setState(() => _loading = false);
    if (!success && mounted) {
      setState(() => _error = 'NFC čtení selhalo. Zkuste znovu.');
    }
  }

  Future<void> _handleSimulate() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final success =
        await ref.read(currentDriverProvider.notifier).simulateLogin();
    setState(() => _loading = false);
    if (!success && mounted) {
      setState(() => _error = 'Přihlášení selhalo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            children: [
              const Spacer(flex: 2),
              // Logo area
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: const Icon(
                  Icons.directions_bus_rounded,
                  size: 56,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'PMDP Krizový Asistent',
                style: Theme.of(context).textTheme.headlineMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Přihlášení řidiče',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              // Blackout indicator
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: AppTheme.blackoutBanner,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.warning_amber_rounded,
                        color: Colors.white, size: 18),
                    SizedBox(width: 8),
                    Text(
                      'BLACKOUT REŽIM AKTIVNÍ',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(flex: 2),
              // NFC scan button
              SizedBox(
                height: 72,
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _loading ? null : _handleNfcScan,
                  icon: const Icon(Icons.nfc_rounded, size: 28),
                  label: const Text('Přiložit NFC čip'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    textStyle: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w700),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // Simulate button
              SizedBox(
                height: 56,
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _loading ? null : _handleSimulate,
                  icon: const Icon(Icons.play_arrow_rounded, size: 24),
                  label: const Text('Simulovat NFC (Demo)'),
                ),
              ),
              const SizedBox(height: 16),
              if (_loading)
                const Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text(
                      'Čtení NFC čipu...',
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              if (_error != null)
                Text(
                  _error!,
                  style: const TextStyle(
                      color: AppTheme.danger, fontWeight: FontWeight.w600),
                ),
              const Spacer(flex: 3),
              Text(
                'PMDP • Offline krizový režim • v2.0',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(fontSize: 12),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
