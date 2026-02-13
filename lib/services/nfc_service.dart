import '../models/driver_profile.dart';

/// Abstract NFC service interface.
/// For MVP we use a simulated implementation.
/// Replace [SimulatedNfcService] with a real NFC plugin implementation later.
abstract class NfcService {
  /// Returns true if NFC hardware is available.
  Future<bool> isAvailable();

  /// Starts listening for NFC tags. Returns a driver ID string read from the tag.
  Future<String?> readDriverTag();

  /// Disposes resources.
  void dispose();
}

/// Simulated NFC service for MVP / demo purposes.
class SimulatedNfcService implements NfcService {
  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<String?> readDriverTag() async {
    // Simulate a 1.5 second NFC read delay
    await Future.delayed(const Duration(milliseconds: 1500));
    return 'D1234'; // Demo driver
  }

  @override
  void dispose() {}
}
