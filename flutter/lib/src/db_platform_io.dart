import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as mobile;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<DatabaseFactory> createDatabaseFactory() async {
  if (Platform.isAndroid || Platform.isIOS) {
    return mobile.databaseFactory;
  }
  sqfliteFfiInit();
  return databaseFactoryFfi;
}

Future<String?> saveBackupToDisk(String contents, String filename) async {
  try {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, filename));
    await file.writeAsString(contents, flush: true);
    return file.path;
  } catch (_) {
    return null;
  }
}
