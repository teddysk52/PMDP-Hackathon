import 'dart:async';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager_ndef/nfc_manager_ndef.dart';
import 'package:ndef_record/ndef_record.dart';
import 'package:nfc_manager_ndef/nfc_manager_ndef.dart';
import 'package:ndef_record/ndef_record.dart';

/// Abstract NFC service interface.
/// For MVP we use a simulated implementation.
/// Replace [SimulatedNfcService] with a real NFC plugin implementation later.
abstract class NfcService {
  /// Returns true if NFC hardware is available.
  Future<bool> isAvailable();

  /// Starts listening for NFC tags. Returns a driver ID string read from the tag.
  Future<String?> readDriverTag();

  /// Starts continuous NFC session. Call stopSession() to stop.
  Future<void> startSession(Function(String driverId) onTagDetected);

  /// Stops the NFC session.
  void stopSession();

  /// Disposes resources.
  void dispose();
}

/// Real NFC service using nfc_manager plugin.
class RealNfcService implements NfcService {
  bool _sessionActive = false;

  @override
  Future<bool> isAvailable() async {
    return await NfcManager.instance.isAvailable();
  }

  @override
  Future<String?> readDriverTag() async {
    final completer = Completer<String?>();
    
    try {
      await NfcManager.instance.startSession(
        onDiscovered: (NfcTag tag) async {
          final driverId = _extractDriverId(tag);
          if (!completer.isCompleted) {
            completer.complete(driverId);
          }
          await NfcManager.instance.stopSession();
        },
        pollingOptions: {
          NfcPollingOption.iso14443,
          NfcPollingOption.iso15693,
        },
      );
      
      // Timeout after 30 seconds
      return await completer.future.timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          NfcManager.instance.stopSession();
          return null;
        },
      );
    } catch (e) {
      return null;
    }
  }

  @override
  Future<void> startSession(Function(String driverId) onTagDetected) async {
    if (_sessionActive) return;
    _sessionActive = true;

    try {
      await NfcManager.instance.startSession(
        onDiscovered: (NfcTag tag) async {
          final driverId = _extractDriverId(tag);
          if (driverId != null) {
            onTagDetected(driverId);
          }
          // Don't stop session - keep listening for more tags
        },
        pollingOptions: {
          NfcPollingOption.iso14443,
          NfcPollingOption.iso15693,
        },
      );
    } catch (e) {
      _sessionActive = false;
    }
  }

  @override
  void stopSession() {
    if (_sessionActive) {
      NfcManager.instance.stopSession();
      _sessionActive = false;
    }
  }

  String? _extractDriverId(NfcTag tag) {
    try {
      print('Processing NFC tag...');
      
      // Use official nfc_manager API to access NDEF data
      final ndef = Ndef.from(tag);
      
      if (ndef == null) {
        print('Tag is not NDEF formatted');
        return null;
      }
      
      final message = ndef.cachedMessage;
      if (message == null) {
        print('No NDEF message found on tag');
        return null;
      }
      
      print('Found ${message.records.length} NDEF records');
      
      // Look for text records
      for (var i = 0; i < message.records.length; i++) {
        final record = message.records[i];
        print('Record $i - TNF: ${record.typeNameFormat}, Type: ${String.fromCharCodes(record.type)}');
        
        // Check if it's a text record (TNF Well Known, Type "T")
        if (record.typeNameFormat == TypeNameFormat.wellKnown &&
            record.type.isNotEmpty &&
            record.type[0] == 0x54) { // "T" in ASCII
          
          final payload = record.payload;
          if (payload.isEmpty) continue;
          
          // NDEF Text Record format:
          // Byte 0: Status byte (bit 7 = encoding, bits 5-0 = language code length)
          // Byte 1-N: Language code (e.g., "en")
          // Byte N+1 onwards: Text
          
          final statusByte = payload[0];
          final langCodeLength = statusByte & 0x3F;
          final textStart = 1 + langCodeLength;
          
          if (payload.length > textStart) {
            final text = String.fromCharCodes(payload.sublist(textStart)).trim();
            print('Extracted text: "$text"');
            
            if (text.isNotEmpty) {
              return text;
            }
          }
        }
      }
      
      print('No text record found in NDEF message');
    } catch (e, stackTrace) {
      print('NFC parsing error: $e');
      print('Stack trace: $stackTrace');
    }
    
    return null;
  }

  @override
  void dispose() {
    stopSession();
  }
}

/// Simulated NFC service for MVP / demo purposes.
class SimulatedNfcService implements NfcService {
  bool _sessionActive = false;
  Timer? _simulationTimer;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<String?> readDriverTag() async {
    // Simulate a 1.5 second NFC read delay
    await Future.delayed(const Duration(milliseconds: 1500));
    return 'D1234'; // Demo driver
  }

  @override
  Future<void> startSession(Function(String driverId) onTagDetected) async {
    if (_sessionActive) return;
    _sessionActive = true;
    
    // In simulation mode, user must click the manual button
    // This mode does NOT auto-trigger - it just waits
  }

  @override
  void stopSession() {
    _sessionActive = false;
    _simulationTimer?.cancel();
    _simulationTimer = null;
  }

  @override
  void dispose() {
    stopSession();
  }
}
