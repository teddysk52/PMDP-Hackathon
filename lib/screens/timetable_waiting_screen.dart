import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/timetable_sync_service.dart';
import '../services/server_discovery_service.dart';
import '../providers/providers.dart';

/// Screen displayed while waiting for timetable assignment
class TimetableWaitingScreen extends ConsumerStatefulWidget {
  final TimetableSyncService syncService;

  const TimetableWaitingScreen({
    super.key,
    required this.syncService,
  });

  @override
  ConsumerState<TimetableWaitingScreen> createState() => _TimetableWaitingScreenState();
}

class _TimetableWaitingScreenState extends ConsumerState<TimetableWaitingScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  String? _statusMessage;
  bool _showSettings = false;
  bool _isDiscovering = false;
  List<String> _discoveredServers = [];
  
  final TextEditingController _serverIpController = TextEditingController();
  final TextEditingController _serverPortController = TextEditingController();
  final ServerDiscoveryService _discoveryService = ServerDiscoveryService();

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();

    // Load current settings
    _loadSettings();
    
    // Auto-start quick discovery on init
    _performQuickDiscovery();
  }

  void _loadSettings() {
    final serverIp = widget.syncService.getServerIp();
    final serverPort = widget.syncService.getServerPort();

    if (serverIp != null) _serverIpController.text = serverIp;
    _serverPortController.text = serverPort.toString();
  }
  
  void _cancelDiscovery() {
    setState(() {
      _isDiscovering = false;
      _statusMessage = 'Hledání zrušeno';
    });
  }

  Future<void> _performQuickDiscovery() async {
    if (_isDiscovering) return;
    
    setState(() {
      _isDiscovering = true;
      _statusMessage = 'Načítám informace o síti...';
    });
    
    try {
      // First get local IP
      final localIp = await _discoveryService.getLocalIpAddress();
      
      if (mounted) {
        final subnet = localIp != null ? localIp.substring(0, localIp.lastIndexOf('.')) : null;
        setState(() {
          _statusMessage = subnet != null 
            ? 'Moje IP: $localIp\nZkouším $subnet.195, .1-.5...'
            : 'Hledám server v síti...';
        });
      }
      
      final servers = await _discoveryService.quickScan();
      
      if (mounted) {
        setState(() {
          _discoveredServers = servers;
          _isDiscovering = false;
          
          if (servers.isNotEmpty) {
            _statusMessage = 'Nalezen server: ${servers.first}';
            // Auto-select first discovered server
            _serverIpController.text = servers.first;
            // Auto-save and start polling
            _saveAndStart();
          } else {
            final localIpInfo = localIp != null ? '\nMoje IP: $localIp' : '';
            final subnet = localIp != null ? localIp.substring(0, localIp.lastIndexOf('.')) : null;
            final hint = subnet != null ? '\n\nServer by měl být na: $subnet.195\nnebo $subnet.1-.5 (hotspot)' : '';
            _statusMessage = 'Server nenalezen.$localIpInfo$hint\nZkuste "Hledat v celé síti" nebo zadat IP ručně.';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDiscovering = false;
          _statusMessage = 'Chyba při hledání serveru: $e';
        });
      }
    }
  }
  
  Future<void> _performFullDiscovery() async {
    if (_isDiscovering) return;
    
    setState(() {
      _isDiscovering = true;
      _statusMessage = 'Prohledávám celou síť (může trvat až 30s)...';
    });
    
    try {
      final servers = await _discoveryService.discoverServers();
      
      if (mounted) {
        setState(() {
          _discoveredServers = servers;
          _isDiscovering = false;
          
          if (servers.isNotEmpty) {
            _statusMessage = 'Nalezeno ${servers.length} serverů';
          } else {
            _statusMessage = 'Žádný server nenalezen';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDiscovering = false;
          _statusMessage = 'Chyba při hledání serveru';
        });
      }
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    _serverIpController.dispose();
    _serverPortController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A202C),
      body: SafeArea(
        child: _showSettings ? _buildSettingsView() : _buildWaitingView(),
      ),
    );
  }

  Widget _buildWaitingView() {
    final serverUrl = widget.syncService.serverUrl;
    final driver = ref.watch(currentDriverProvider);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Animated icon
            if (_isDiscovering)
              RotationTransition(
                turns: _animationController,
                child: const Icon(
                  Icons.search,
                  size: 80,
                  color: Colors.blue,
                ),
              )
            else
              RotationTransition(
                turns: _animationController,
                child: const Icon(
                  Icons.sync,
                  size: 80,
                  color: Colors.orange,
                ),
              ),
            const SizedBox(height: 32),

            // Main message
            Text(
              _isDiscovering ? 'Hledání serveru...' : 'Čekání na jízdní řád',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),

            // Status message
            Text(
              _statusMessage ?? 'Připojuji se k dispečinku...',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 16,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),

            // Connection info
            if (serverUrl != null && driver != null) ...[
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white24),
                ),
                child: Column(
                  children: [
                    _buildInfoRow(Icons.wifi, 'Server', serverUrl),
                    const SizedBox(height: 12),
                    _buildInfoRow(Icons.person, 'ID řidiče', driver.id),
                    if (widget.syncService.lastSyncTime != null) ...[
                      const SizedBox(height: 12),
                      _buildInfoRow(
                        Icons.access_time,
                        'Poslední pokus',
                        _formatTime(widget.syncService.lastSyncTime!),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 32),
            ],

            // Discovered servers (if any)
            if (_discoveredServers.isNotEmpty && !_isDiscovering) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
                ),
                child: Column(
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.check_circle, color: Colors.green, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'Nalezené servery:',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ..._discoveredServers.map((server) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        server,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontFamily: 'monospace',
                        ),
                      ),
                    )),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],

            // Loading indicator
            if (!_isDiscovering && serverUrl != null) ...[
              const SizedBox(
                width: 200,
                child: LinearProgressIndicator(
                  backgroundColor: Colors.white24,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.orange),
                ),
              ),
              const SizedBox(height: 16),

              const Text(
                'Automatické zkoušení každých 10 sekund',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 48),
            ],

            // Cancel button when discovering
            if (_isDiscovering) ...[
              OutlinedButton.icon(
                onPressed: _cancelDiscovery,
                icon: const Icon(Icons.cancel),
                label: const Text('Zrušit hledání'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: const BorderSide(color: Colors.red),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                ),
              ),
              const SizedBox(height: 48),
            ],

            // Action buttons
            if (!_isDiscovering) ...[
              // Quick hotspot buttons
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _testSpecificIp('192.168.43.1'),
                    icon: const Icon(Icons.phone_android, size: 16),
                    label: const Text('Android Hotspot', style: TextStyle(fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.green,
                      side: const BorderSide(color: Colors.green),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _testSpecificIp('172.20.10.1'),
                    icon: const Icon(Icons.phone_iphone, size: 16),
                    label: const Text('iOS Hotspot', style: TextStyle(fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.green,
                      side: const BorderSide(color: Colors.green),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _performQuickDiscovery,
                icon: const Icon(Icons.search),
                label: const Text('Znovu hledat server'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.blue,
                  side: const BorderSide(color: Colors.blue),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    _showSettings = true;
                  });
                },
                icon: const Icon(Icons.settings),
                label: const Text('Nastavení připojení'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white70,
                  side: const BorderSide(color: Colors.white24),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSettingsView() {
    final driver = ref.watch(currentDriverProvider);
    
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () {
                  setState(() {
                    _showSettings = false;
                  });
                },
                icon: const Icon(Icons.arrow_back, color: Colors.white),
              ),
              const SizedBox(width: 8),
              const Text(
                'Nastavení připojení',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          
          // Driver info (read-only)
          if (driver != null) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.blue.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.person, color: Colors.blue, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'Přihlášený řidič:',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${driver.name} (${driver.id})',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    driver.depot,
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
          
          // Discovery buttons
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _isDiscovering ? null : _performQuickDiscovery,
                  icon: _isDiscovering 
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      )
                    : const Icon(Icons.search),
                  label: Text(_isDiscovering ? 'Hledám...' : 'Rychlé hledání'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _isDiscovering ? null : _performFullDiscovery,
                  icon: const Icon(Icons.wifi_find),
                  label: const Text('Úplná síť'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ],
          ),
          
          const SizedBox(height: 24),
          const Divider(color: Colors.white24),
          const SizedBox(height: 24),
          
          // Manual input section
          const Text(
            'Nebo zadejte ručně:',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 16),

          // Server IP
          TextField(
            controller: _serverIpController,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              labelText: 'IP adresa serveru',
              labelStyle: TextStyle(color: Colors.white70),
              hintText: '192.168.1.100',
              hintStyle: TextStyle(color: Colors.white38),
              enabledBorder: OutlineInputBorder(
                borderSide: BorderSide(color: Colors.white24),
              ),
              focusedBorder: OutlineInputBorder(
                borderSide: BorderSide(color: Colors.orange),
              ),
            ),
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 16),

          // Server Port
          TextField(
            controller: _serverPortController,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              labelText: 'Port',
              labelStyle: TextStyle(color: Colors.white70),
              hintText: '8080',
              hintStyle: TextStyle(color: Colors.white38),
              enabledBorder: OutlineInputBorder(
                borderSide: BorderSide(color: Colors.white24),
              ),
              focusedBorder: OutlineInputBorder(
                borderSide: BorderSide(color: Colors.orange),
              ),
            ),
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 32),

          // Discovered servers list
          if (_discoveredServers.isNotEmpty) ...[
            const Text(
              'Nalezené servery (klikněte pro vybrání):',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 12),
            ..._discoveredServers.map((server) => Card(
              color: _serverIpController.text == server 
                ? Colors.green.withValues(alpha: 0.2)
                : Colors.white10,
              child: ListTile(
                leading: Icon(
                  _serverIpController.text == server 
                    ? Icons.check_circle 
                    : Icons.circle_outlined,
                  color: _serverIpController.text == server 
                    ? Colors.green 
                    : Colors.white54,
                ),
                title: Text(
                  server,
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: 'monospace',
                  ),
                ),
                onTap: () {
                  setState(() {
                    _serverIpController.text = server;
                  });
                },
              ),
            )),
            const SizedBox(height: 24),
          ],

          // Test connection button
          ElevatedButton.icon(
            onPressed: _testConnection,
            icon: const Icon(Icons.wifi_find),
            label: const Text('Otestovat připojení'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
          ),
          const SizedBox(height: 16),

          // Save button
          ElevatedButton.icon(
            onPressed: _saveAndStart,
            icon: const Icon(Icons.save),
            label: const Text('Uložit a spustit'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, color: Colors.white54, size: 20),
        const SizedBox(width: 12),
        Text(
          '$label: ',
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 14,
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _testConnection() async {
    final serverIp = _serverIpController.text.trim();
    if (serverIp.isEmpty) {
      _showSnackBar('Zadejte IP adresu serveru', Colors.red);
      return;
    }

    final driver = ref.read(currentDriverProvider);
    if (driver == null) {
      _showSnackBar('Chyba: Není přihlášený žádný řidič', Colors.red);
      return;
    }

    // Temporarily set connection for testing
    final port = int.tryParse(_serverPortController.text) ?? 8080;
    await widget.syncService.setServerConnection(
      serverIp: serverIp,
      serverPort: port,
      driverId: driver.id, // Use driver ID from logged-in driver
    );

    final isConnected = await widget.syncService.testConnection();
    
    if (mounted) {
      _showSnackBar(
        isConnected ? 'Připojení úspěšné!' : 'Nelze se připojit k serveru',
        isConnected ? Colors.green : Colors.red,
      );
    }
  }
  
  Future<void> _testSpecificIp(String ip) async {
    setState(() {
      _isDiscovering = true;
      _statusMessage = 'Testuji $ip...';
    });
    
    try {
      final driver = ref.read(currentDriverProvider);
      if (driver == null) {
        _showSnackBar('Chyba: Není přihlášený žádný řidič', Colors.red);
        setState(() => _isDiscovering = false);
        return;
      }
      
      // Test the specific IP
      await widget.syncService.setServerConnection(
        serverIp: ip,
        serverPort: 8080,
        driverId: driver.id,
      );
      
      final isConnected = await widget.syncService.testConnection();
      
      if (mounted) {
        setState(() {
          _isDiscovering = false;
          if (isConnected) {
            _discoveredServers = [ip];
            _serverIpController.text = ip;
            _statusMessage = 'Server nalezen na $ip!';
            _showSnackBar('✓ Server nalezen na $ip', Colors.green);
            // Auto-start polling
            _saveAndStart();
          } else {
            _statusMessage = 'Server na $ip nenalezen';
            _showSnackBar('✗ Server na $ip neodpovídá', Colors.orange);
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDiscovering = false;
          _statusMessage = 'Chyba při testování $ip';
        });
        _showSnackBar('Chyba: $e', Colors.red);
      }
    }
  }

  Future<void> _saveAndStart() async {
    final serverIp = _serverIpController.text.trim();
    final port = int.tryParse(_serverPortController.text) ?? 8080;
    
    final driver = ref.read(currentDriverProvider);
    if (driver == null) {
      _showSnackBar('Chyba: Není přihlášený žádný řidič', Colors.red);
      return;
    }

    if (serverIp.isEmpty) {
      _showSnackBar('Vyplňte IP adresu serveru', Colors.red);
      return;
    }

    await widget.syncService.setServerConnection(
      serverIp: serverIp,
      serverPort: port,
      driverId: driver.id, // Use driver ID from logged-in driver
    );

    widget.syncService.startPolling();

    if (mounted) {
      setState(() {
        _showSettings = false;
        _statusMessage = 'Hledám jízdní řád...';
      });
      _showSnackBar('Nastavení uloženo, začínám hledat jízdní řád', Colors.green);
    }
  }

  void _showSnackBar(String message, Color backgroundColor) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: backgroundColor,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:${time.second.toString().padLeft(2, '0')}';
  }
}
