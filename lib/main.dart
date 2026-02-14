import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'app.dart';
import 'services/caching_tile_provider.dart';
import 'theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Hive for local storage
  await Hive.initFlutter();
  await Hive.openBox('driver_box');
  await Hive.openBox('trips_box');
  await Hive.openBox('messages_box');
  await Hive.openBox('announcements_box');
  await Hive.openBox('settings_box');

  // Initialize tile cache for offline maps
  await CachingTileProvider.initialize();

  // Force portrait orientation (driver use-case)
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  // Dark status bar for dark theme
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
    ),
  );

  runApp(
    const ProviderScope(
      child: PmdpMaterialApp(),
    ),
  );
}

class PmdpMaterialApp extends StatelessWidget {
  const PmdpMaterialApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PMDP Krizový Asistent',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: const PmdpApp(),
    );
  }
}
