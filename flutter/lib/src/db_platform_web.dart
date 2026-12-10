import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

Future<DatabaseFactory> createDatabaseFactory() async {
  return databaseFactoryFfiWeb;
}

Future<String?> saveBackupToDisk(String contents, String filename) async {
  return null;
}
