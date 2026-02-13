import 'package:uuid/uuid.dart';
import '../models/models.dart';
import '../services/local_db_datasource.dart';

class PassengerRepository {
  final LocalDbDataSource _dbDs;
  final _uuid = const Uuid();

  PassengerRepository(this._dbDs);

  List<PassengerAnnouncement> getAnnouncements() {
    return _dbDs.getAnnouncements();
  }

  Future<PassengerAnnouncement> publishAnnouncement({
    required String templateId,
    required String content,
  }) async {
    final ann = PassengerAnnouncement(
      id: _uuid.v4(),
      templateId: templateId,
      content: content,
      createdAt: DateTime.now(),
    );
    final all = _dbDs.getAnnouncements();
    all.insert(0, ann);
    await _dbDs.saveAnnouncements(all);
    return ann;
  }
}
