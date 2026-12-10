import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'src/app_engine.dart';
import 'src/core_db.dart';
import 'src/theme_hud_papyrus.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> configMap = <String, dynamic>{};
  List<Map<String, dynamic>> protocols = <Map<String, dynamic>>[];

  try {
    final rawConfig = await rootBundle.loadString('assets/app_config.json');
    configMap = (jsonDecode(rawConfig) as Map).cast<String, dynamic>();
  } catch (e) {
    debugPrint('Config load failed: $e');
  }

  try {
    final rawProtocols = await rootBundle.loadString('assets/protocols.json');
    final decoded = jsonDecode(rawProtocols);
    if (decoded is Map && decoded['protocols'] is List) {
      protocols = (decoded['protocols'] as List)
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
    }
  } catch (e) {
    debugPrint('Protocols load failed: $e');
  }

  final config = AppConfig.fromMap(configMap);
  final db = CoreDb.instance;
  await db.open(secret: 'alshefa-ramun-2026');

  runApp(
    AlShefaApp(
      config: config,
      db: db,
      protocols: protocols,
    ),
  );
}

class AlShefaApp extends StatelessWidget {
  final AppConfig config;
  final CoreDb db;
  final List<Map<String, dynamic>> protocols;

  const AlShefaApp({
    super.key,
    required this.config,
    required this.db,
    required this.protocols,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: config.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(config.palette).copyWith(
        extensions: <ThemeExtension<dynamic>>[config.palette],
      ),
      home: AppEngine(
        config: config,
        db: db,
        protocols: protocols,
      ),
    );
  }
}
