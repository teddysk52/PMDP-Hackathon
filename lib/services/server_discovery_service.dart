import 'dart:async';
import 'dart:io';
import 'package:http/http.dart' as http;

/// Service for discovering PMDP dispatch server on local network
class ServerDiscoveryService {
  static const int _serverPort = 8080;
  static const Duration _timeout = Duration(seconds: 2);
  
  String? _localIpAddress;
  
  /// Get the local IP address of this device
  String? get localIpAddress => _localIpAddress;
  
  /// Get local IP address
  Future<String?> getLocalIpAddress() async {
    try {
      final interfaces = await NetworkInterface.list(
        includeLinkLocal: false,
        type: InternetAddressType.IPv4,
      );
      
      if (interfaces.isEmpty) return null;
      
      // Find WiFi interface first
      for (final interface in interfaces) {
        if (interface.name.toLowerCase().contains('lo')) continue;
        
        if (interface.name.toLowerCase().contains('wlan') ||
            interface.name.toLowerCase().contains('wl') ||
            interface.name.toLowerCase().contains('wifi')) {
          if (interface.addresses.isNotEmpty) {
            _localIpAddress = interface.addresses.first.address;
            return _localIpAddress;
          }
        }
      }
      
      // Fallback to any non-loopback interface
      for (final interface in interfaces) {
        if (interface.name.toLowerCase().contains('lo')) continue;
        if (interface.addresses.isNotEmpty) {
          _localIpAddress = interface.addresses.first.address;
          return _localIpAddress;
        }
      }
      
    } catch (e) {
      // Silently fail
    }
    return null;
  }
  
  /// Discover servers on the local network
  /// Returns list of discovered server IPs
  Future<List<String>> discoverServers() async {
    final List<String> foundServers = [];
    
    try {
      // Get local network interfaces
      final interfaces = await NetworkInterface.list(
        includeLinkLocal: false,
        type: InternetAddressType.IPv4,
      );
      
      if (interfaces.isEmpty) {
        return foundServers;
      }
      
      // Get the first WiFi/Ethernet interface
      NetworkInterface? primaryInterface;
      for (final interface in interfaces) {
        // Skip loopback
        if (interface.name.toLowerCase().contains('lo')) continue;
        // Prefer WiFi or Ethernet
        if (interface.name.toLowerCase().contains('wlan') ||
            interface.name.toLowerCase().contains('eth') ||
            interface.name.toLowerCase().contains('en')) {
          primaryInterface = interface;
          break;
        }
      }
      
      primaryInterface ??= interfaces.first;
      
      if (primaryInterface.addresses.isEmpty) {
        return foundServers;
      }
      
      final localIp = primaryInterface.addresses.first.address;
      final subnet = _getSubnet(localIp);
      
      if (subnet == null) {
        return foundServers;
      }
      
      // Scan common IP ranges in the subnet
      final futures = <Future<void>>[];
      
      // Scan .1 to .254 (skip .0 and .255)
      for (int i = 1; i < 255; i++) {
        final testIp = '$subnet.$i';
        futures.add(_testServer(testIp).then((isServer) {
          if (isServer) {
            foundServers.add(testIp);
          }
        }));
      }
      
      // Wait for all tests to complete (with overall timeout)
      await Future.wait(futures).timeout(
        const Duration(seconds: 30),
        onTimeout: () => [],
      );
      
    } catch (e) {
      // Silently fail - return what we found
    }
    
    return foundServers;
  }
  
  /// Test if a specific IP is running PMDP server
  Future<bool> _testServer(String ip) async {
    try {
      final url = 'http://$ip:$_serverPort/health';
      final response = await http.get(Uri.parse(url)).timeout(_timeout);
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }
  
  /// Extract subnet from IP address (e.g., "192.168.1.100" -> "192.168.1")
  String? _getSubnet(String ip) {
    final parts = ip.split('.');
    if (parts.length != 4) return null;
    return '${parts[0]}.${parts[1]}.${parts[2]}';
  }
  
  /// Quick scan - test likely server IPs
  /// Priority: .195 (common server IP), then .1-.5 (hotspot/gateway), then .196-199
  Future<List<String>> quickScan() async {
    final List<String> foundServers = [];
    
    try {
      // Get local IP first
      final localIp = await getLocalIpAddress();
      if (localIp == null) return foundServers;
      
      final subnet = _getSubnet(localIp);
      if (subnet == null) return foundServers;
      
      // Priority IPs to test
      final priorityIps = <String>[];
      
      // 1. FIRST: Check .195 - this is where server typically creates its IP
      priorityIps.add('$subnet.195');
      
      // 2. Common hotspot gateways (if connecting via hotspot)
      priorityIps.add('192.168.43.1');  // Android hotspot
      priorityIps.add('172.20.10.1');   // iOS hotspot
      
      // 3. Low IPs (.1-.5) for gateway/manual static IPs
      for (int i = 1; i <= 5; i++) {
        priorityIps.add('$subnet.$i');
      }
      
      // 4. IPs around .195 (if server assigned IP nearby)
      for (int i = 196; i <= 199; i++) {
        priorityIps.add('$subnet.$i');
      }
      for (int i = 194; i >= 190; i--) {
        priorityIps.add('$subnet.$i');
      }
      
      // Remove duplicates
      final uniqueIps = priorityIps.toSet().toList();
      
      // Test each IP sequentially
      for (final ip in uniqueIps) {
        if (await _testServer(ip)) {
          foundServers.add(ip);
          return foundServers; // Found one, return immediately
        }
      }
      
    } catch (e) {
      // Silently fail
    }
    
    return foundServers;
  }
  
  /// Full subnet scan - use only when quick scan fails
  /// Tests IPs in batches for better performance  
  Future<void> _sweepSubnet(String subnet, List<String> foundServers) async {
    const int batchSize = 20; // Test 20 IPs at a time
    
    for (int startIdx = 1; startIdx < 255; startIdx += batchSize) {
      final endIdx = (startIdx + batchSize < 255) ? startIdx + batchSize : 255;
      
      // Test batch in parallel
      final futures = <Future<void>>[];
      for (int i = startIdx; i < endIdx; i++) {
        final testIp = '$subnet.$i';
        futures.add(_testServer(testIp).then((isServer) {
          if (isServer && !foundServers.contains(testIp)) {
            foundServers.add(testIp);
          }
        }));
      }
      
      // Wait for batch to complete
      await Future.wait(futures).timeout(
        const Duration(seconds: 3),
        onTimeout: () => [],
      );
      
      // If we found a server, stop scanning
      if (foundServers.isNotEmpty) {
        break;
      }
    }
  }
}
