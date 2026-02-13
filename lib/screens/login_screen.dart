import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/providers.dart';
import '../services/nfc_service.dart';
import '../theme.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _loading = false;
  bool _nfcListening = false;
  String? _error;
  String _statusMessage = 'Připraveno ke čtení NFC...';
  
  // Keep a reference to the NFC service for cleanup
  NfcService? _nfcService;

  @override
  void initState() {
    super.initState();
    // Automatically start NFC session when screen loads
    _startNfcListening();
  }

  @override
  void dispose() {
    // Stop NFC session when leaving the screen
    // Use saved reference instead of ref.read() to avoid accessing disposed widget
    _nfcService?.stopSession();
    super.dispose();
  }

  Future<void> _startNfcListening() async {
    final nfcService = ref.read(nfcServiceProvider);
    _nfcService = nfcService; // Save reference for cleanup
    final driverNotifier = ref.read(currentDriverProvider.notifier);
    final available = await nfcService.isAvailable();
    
    if (!available) {
      if (!mounted) return;
      setState(() {
        _error = 'NFC není k dispozici na tomto zařízení';
        _statusMessage = 'NFC není dostupné';
      });
      return;
    }

    if (!mounted) return;
    setState(() {
      _nfcListening = true;
      _statusMessage = '📡 Čekám na NFC čip...';
      _error = null;
    });

    await nfcService.startSession((driverId) async {
      if (!mounted) return;
      
      setState(() {
        _loading = true;
        _statusMessage = 'Načítám profil řidiče...';
      });

      // Login with the detected driver ID
      try {
        final success = await driverNotifier.loginWithId(driverId);
        
        if (!mounted) return;
        
        if (!success) {
          setState(() {
            _loading = false;
            _error = 'Neznámý NFC čip. ID: $driverId';
            _statusMessage = '📡 Čekám na NFC čip...';
          });
        }
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = 'Chyba při přihlašování';
          _statusMessage = '📡 Čekám na NFC čip...';
        });
      }
    });
  }

  Future<void> _handleManualNfcScan() async {
    setState(() {
      _loading = true;
      _error = null;
      _statusMessage = 'Načítám NFC...';
    });
    final success = await ref.read(currentDriverProvider.notifier).nfcLogin();
    setState(() => _loading = false);
    if (!success && mounted) {
      setState(() {
        _error = 'NFC čtení selhalo. Zkuste znovu.';
        _statusMessage = '📡 Čekám na NFC čip...';
      });
    }
  }

  Future<void> _handleSimulate() async {
    setState(() {
      _loading = true;
      _error = null;
      _statusMessage = 'Simuluji přihlášení...';
    });
    final success =
        await ref.read(currentDriverProvider.notifier).simulateLogin();
    setState(() => _loading = false);
    if (!success && mounted) {
      setState(() {
        _error = 'Přihlášení selhalo.';
        _statusMessage = '📡 Čekám na NFC čip...';
      });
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
              const Spacer(flex: 1),
              // NFC Status Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: _nfcListening 
                    ? AppTheme.primary.withValues(alpha: 0.1)
                    : Colors.grey.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _nfcListening ? AppTheme.primary : Colors.grey,
                    width: 2,
                  ),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.nfc_rounded,
                      size: 48,
                      color: _nfcListening ? AppTheme.primary : Colors.grey,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _statusMessage,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: _nfcListening ? AppTheme.primary : Colors.grey,
                      ),
                    ),
                    if (_nfcListening && !_loading)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              AppTheme.primary.withValues(alpha: 0.5),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Spacer(flex: 1),
              // Manual NFC scan button (backup)
              SizedBox(
                height: 56,
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _loading ? null : _handleManualNfcScan,
                  icon: const Icon(Icons.touch_app_rounded, size: 24),
                  label: const Text('Manuální NFC scan'),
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
              if (_loading && _statusMessage.isNotEmpty)
                Column(
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 12),
                    Text(
                      _statusMessage,
                      style: const TextStyle(color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: AppTheme.danger, fontWeight: FontWeight.w600),
                  ),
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
