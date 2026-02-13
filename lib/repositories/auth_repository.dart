import '../models/models.dart';
import '../services/local_asset_datasource.dart';
import '../services/local_db_datasource.dart';
import '../services/nfc_service.dart';

class AuthRepository {
  final LocalAssetDataSource _assetDs;
  final LocalDbDataSource _dbDs;
  final NfcService _nfcService;

  AuthRepository(this._assetDs, this._dbDs, this._nfcService);

  /// Try to restore a logged-in driver from local storage.
  DriverProfile? getCurrentDriver() {
    return _dbDs.getDriver();
  }

  /// Simulate NFC scan – reads tag and finds matching driver in asset data.
  Future<DriverProfile?> loginViaNfc() async {
    final driverId = await _nfcService.readDriverTag();
    if (driverId == null) return null;
    return _loginById(driverId);
  }

  /// Direct login by ID (for "Simulate NFC Scan" button).
  Future<DriverProfile?> simulateLogin({String driverId = 'D1234'}) async {
    await Future.delayed(const Duration(milliseconds: 800));
    return _loginById(driverId);
  }

  Future<DriverProfile?> _loginById(String driverId) async {
    final drivers = await _assetDs.loadDrivers();
    final driver = drivers.where((d) => d.id == driverId).firstOrNull;
    if (driver != null) {
      await _dbDs.saveDriver(driver);
    }
    return driver;
  }

  Future<void> logout() async {
    await _dbDs.clearDriver();
  }
}
