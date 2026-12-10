import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:pointycastle/export.dart';
import 'package:sqflite_common/sqlite_api.dart';

import 'db_platform_io.dart'
    if (dart.library.js_interop) 'db_platform_web.dart';

const List<String> kDbTables = <String>[
  'patients',
  'visits_queue',
  'treatment_sessions',
  'financial_ledger',
  'custom_protocols',
  'research_analytics',
  'app_meta',
];

num numOr(Object? value, [num fallback = 0]) {
  if (value is num) return value;
  if (value is String) return num.tryParse(value) ?? fallback;
  return fallback;
}

String textOr(Object? value, [String fallback = '']) =>
    value == null ? fallback : value.toString();

class CoreDb {
  CoreDb._();
  static final CoreDb instance = CoreDb._();

  Database? _db;
  DatabaseFactory? _factory;
  String encryptionSecret = 'alshefa-ramun-2026';

  Database get _require {
    final db = _db;
    if (db == null) {
      throw StateError('CoreDb.open() must be called before using the database.');
    }
    return db;
  }

  bool get isOpen => _db != null;

  Future<void> open({String? secret}) async {
    if (_db != null) return;
    if (secret != null && secret.isNotEmpty) encryptionSecret = secret;
    _factory = await createDatabaseFactory();
    final path = kIsWeb
        ? 'alshefa_physio.db'
        : p.join(await _factory!.getDatabasesPath(), 'alshefa_physio.db');
    _db = await _factory!.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: _onCreate,
      ),
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE patients (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT,
        age INTEGER,
        gender TEXT,
        address TEXT,
        diagnosis TEXT,
        protocol_id TEXT,
        regular_fee REAL DEFAULT 0,
        notes TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE visits_queue (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        patient_id TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'waiting',
        therapist TEXT,
        queue_date TEXT NOT NULL,
        queued_at TEXT NOT NULL,
        started_at TEXT,
        completed_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE treatment_sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        patient_id TEXT NOT NULL,
        session_no INTEGER NOT NULL,
        pain_before REAL DEFAULT 0,
        pain_after REAL DEFAULT 0,
        rom REAL DEFAULT 0,
        recovery_pct REAL DEFAULT 0,
        modality TEXT,
        protocol_id TEXT,
        therapist TEXT,
        notes TEXT,
        fee REAL DEFAULT 0,
        completed_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE financial_ledger (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        patient_id TEXT NOT NULL,
        session_id INTEGER,
        amount REAL NOT NULL,
        type TEXT NOT NULL,
        status TEXT NOT NULL,
        note TEXT,
        created_at TEXT NOT NULL,
        settled_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE custom_protocols (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title_en TEXT NOT NULL,
        title_bn TEXT,
        diagnosis TEXT,
        overview TEXT,
        exercises TEXT,
        modalities TEXT,
        red_flags TEXT,
        home_chart TEXT,
        image_base64 TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE research_analytics (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        patient_ref TEXT NOT NULL,
        age INTEGER,
        gender TEXT,
        diagnosis TEXT,
        protocol_id TEXT,
        modality TEXT,
        session_no INTEGER,
        pain_before REAL,
        pain_after REAL,
        rom REAL,
        recovery_pct REAL,
        completed_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE app_meta (
        key TEXT PRIMARY KEY,
        value TEXT
      )
    ''');
    await db.execute(
        'CREATE INDEX idx_sessions_patient ON treatment_sessions(patient_id)');
    await db.execute(
        'CREATE INDEX idx_ledger_status ON financial_ledger(status, type)');
    await db.execute(
        'CREATE INDEX idx_queue_date ON visits_queue(queue_date, status)');
    await db.insert('app_meta', {'key': 'schema', 'value': '1'});
  }

  int _firstInt(List<Map<String, Object?>> rows) {
    if (rows.isEmpty) return 0;
    return numOr(rows.first.values.first).toInt();
  }

  // ---------------------------------------------------------------- patients
  Future<String> nextPatientCode() async {
    final rows = await _require.rawQuery('SELECT COUNT(*) FROM patients');
    return 'AL-P-${(_firstInt(rows) + 1).toString().padLeft(3, '0')}';
  }

  Future<List<Map<String, Object?>>> patients({String? search}) async {
    if (search == null || search.trim().isEmpty) {
      return _require.query('patients', orderBy: 'created_at DESC');
    }
    final q = '%${search.trim()}%';
    return _require.query(
      'patients',
      where: 'name LIKE ? OR phone LIKE ? OR id LIKE ? OR diagnosis LIKE ?',
      whereArgs: [q, q, q, q],
      orderBy: 'created_at DESC',
    );
  }

  Future<Map<String, Object?>?> patient(String id) async {
    final rows =
        await _require.query('patients', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> createPatient(Map<String, Object?> patient) async {
    await _require.insert('patients', patient,
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> updatePatient(String id, Map<String, Object?> data) async {
    await _require.update('patients', data,
        where: 'id = ?', whereArgs: [id]);
  }

  // ------------------------------------------------------------------- queue
  Future<void> enqueue(String patientId, {String? therapist}) async {
    final now = DateTime.now();
    final today = _dayKey(now);
    final existing = await _require.query(
      'visits_queue',
      where: 'patient_id = ? AND queue_date = ? AND status != ?',
      whereArgs: [patientId, today, 'done'],
      limit: 1,
    );
    if (existing.isNotEmpty) return;
    await _require.insert('visits_queue', {
      'patient_id': patientId,
      'status': 'waiting',
      'therapist': therapist,
      'queue_date': today,
      'queued_at': now.toIso8601String(),
    });
  }

  Future<List<Map<String, Object?>>> queueToday({String? status}) async {
    final today = _dayKey(DateTime.now());
    final where = StringBuffer('q.queue_date = ?');
    final args = <Object?>[today];
    if (status != null) {
      where.write(' AND q.status = ?');
      args.add(status);
    }
    return _require.rawQuery('''
      SELECT q.*, p.name, p.phone, p.diagnosis, p.protocol_id,
             (SELECT COUNT(*) FROM treatment_sessions s WHERE s.patient_id = p.id) AS total_sessions
      FROM visits_queue q JOIN patients p ON p.id = q.patient_id
      WHERE $where
      ORDER BY CASE q.status WHEN 'waiting' THEN 0 WHEN 'in_session' THEN 1 ELSE 2 END,
               q.queued_at ASC
    ''', args);
  }

  Future<void> setQueueStatus(int queueId, String status) async {
    final now = DateTime.now().toIso8601String();
    final data = <String, Object?>{'status': status};
    if (status == 'in_session') data['started_at'] = now;
    if (status == 'done') data['completed_at'] = now;
    await _require
        .update('visits_queue', data, where: 'id = ?', whereArgs: [queueId]);
  }

  Future<void> removeFromQueue(int queueId) async {
    await _require.delete('visits_queue', where: 'id = ?', whereArgs: [queueId]);
  }

  // ---------------------------------------------------------------- sessions
  Future<int> completeSession({
    required String patientId,
    required double painBefore,
    required double painAfter,
    required double rom,
    required double recoveryPct,
    required String modality,
    required String protocolId,
    required String therapist,
    double? fee,
    String? notes,
  }) async {
    final db = _require;
    final now = DateTime.now();
    final patient = await this.patient(patientId);
    final countRows = await db.rawQuery(
        'SELECT COUNT(*) FROM treatment_sessions WHERE patient_id = ?',
        [patientId]);
    final sessionNo = _firstInt(countRows) + 1;
    final effectiveFee = fee ?? numOr(patient?['regular_fee']);

    final sessionId = await db.insert('treatment_sessions', {
      'patient_id': patientId,
      'session_no': sessionNo,
      'pain_before': painBefore,
      'pain_after': painAfter,
      'rom': rom,
      'recovery_pct': recoveryPct,
      'modality': modality,
      'protocol_id': protocolId,
      'therapist': therapist,
      'notes': notes,
      'fee': effectiveFee,
      'completed_at': now.toIso8601String(),
    });

    if (effectiveFee > 0) {
      await db.insert('financial_ledger', {
        'patient_id': patientId,
        'session_id': sessionId,
        'amount': effectiveFee,
        'type': 'charge',
        'status': 'unsettled',
        'note': 'Session $sessionNo auto-billing',
        'created_at': now.toIso8601String(),
      });
    }

    await db.insert('research_analytics', {
      'patient_ref': patientId,
      'age': patient?['age'],
      'gender': patient?['gender'],
      'diagnosis': patient?['diagnosis'],
      'protocol_id': protocolId,
      'modality': modality,
      'session_no': sessionNo,
      'pain_before': painBefore,
      'pain_after': painAfter,
      'rom': rom,
      'recovery_pct': recoveryPct,
      'completed_at': now.toIso8601String(),
    });

    await db.update(
      'visits_queue',
      {'status': 'done', 'completed_at': now.toIso8601String()},
      where: 'patient_id = ? AND status != ?',
      whereArgs: [patientId, 'done'],
    );
    return sessionId;
  }

  Future<List<Map<String, Object?>>> sessionsForPatient(String patientId) {
    return _require.query(
      'treatment_sessions',
      where: 'patient_id = ?',
      whereArgs: [patientId],
      orderBy: 'session_no DESC',
    );
  }

  Future<List<Map<String, Object?>>> sessionsToday() async {
    final today = _dayKey(DateTime.now());
    return _require.rawQuery('''
      SELECT s.*, p.name FROM treatment_sessions s
      JOIN patients p ON p.id = s.patient_id
      WHERE date(s.completed_at) = ?
      ORDER BY s.completed_at DESC
    ''', [today]);
  }

  Future<List<Map<String, Object?>>> sessionsAll() {
    return _require.rawQuery('''
      SELECT s.*, p.diagnosis AS patient_diagnosis,
             p.gender AS patient_gender, p.age AS patient_age
      FROM treatment_sessions s
      LEFT JOIN patients p ON p.id = s.patient_id
      ORDER BY s.completed_at ASC
    ''');
  }

  // ----------------------------------------------------------------- billing
  Future<List<Map<String, Object?>>> ledgerForPatient(String patientId) {
    return _require.query(
      'financial_ledger',
      where: 'patient_id = ?',
      whereArgs: [patientId],
      orderBy: 'created_at DESC',
    );
  }

  Future<List<Map<String, Object?>>> unsettledCharges({bool todayOnly = false}) async {
    final args = <Object?>[];
    var clause = "l.type = 'charge' AND l.status = 'unsettled'";
    if (todayOnly) {
      clause += ' AND date(l.created_at) = ?';
      args.add(_dayKey(DateTime.now()));
    }
    return _require.rawQuery('''
      SELECT l.*, p.name, p.phone,
             (SELECT s.session_no FROM treatment_sessions s WHERE s.id = l.session_id) AS session_no
      FROM financial_ledger l JOIN patients p ON p.id = l.patient_id
      WHERE $clause
      ORDER BY l.created_at DESC
    ''', args);
  }

  Future<int> unsettledChargeCount({bool todayOnly = false}) async {
    final rows = await unsettledCharges(todayOnly: todayOnly);
    return rows.length;
  }

  Future<void> collectPayment(int ledgerId) async {
    final db = _require;
    final now = DateTime.now();
    final rows = await db
        .query('financial_ledger', where: 'id = ?', whereArgs: [ledgerId], limit: 1);
    if (rows.isEmpty) return;
    final charge = rows.first;
    await db.update(
      'financial_ledger',
      {'status': 'paid', 'settled_at': now.toIso8601String()},
      where: 'id = ?',
      whereArgs: [ledgerId],
    );
    await db.insert('financial_ledger', {
      'patient_id': charge['patient_id'],
      'session_id': charge['session_id'],
      'amount': charge['amount'],
      'type': 'payment',
      'status': 'settled',
      'note': 'Collected for ledger #$ledgerId',
      'created_at': now.toIso8601String(),
      'settled_at': now.toIso8601String(),
    });
  }

  Future<void> markDue(int ledgerId) async {
    await _require.update(
      'financial_ledger',
      {'status': 'due'},
      where: 'id = ?',
      whereArgs: [ledgerId],
    );
  }

  Future<void> collectPatientDues(String patientId) async {
    final charges = await _require.query('financial_ledger',
        where: "patient_id = ? AND type = 'charge' AND status IN ('unsettled','due')",
        whereArgs: [patientId]);
    for (final c in charges) {
      await collectPayment(numOr(c['id']).toInt());
    }
  }

  // ------------------------------------------------------------ accounts/lock
  Future<Map<String, num>> accountsSummary() async {
    final db = _require;
    final today = _dayKey(DateTime.now());
    final collected = _firstInt(await db.rawQuery(
        "SELECT COALESCE(SUM(amount),0) FROM financial_ledger WHERE type='payment' AND date(settled_at)=?",
        [today]));
    final chargedToday = _firstInt(await db.rawQuery(
        "SELECT COALESCE(SUM(amount),0) FROM financial_ledger WHERE type='charge' AND date(created_at)=?",
        [today]));
    final outstanding = _firstInt(await db.rawQuery(
        "SELECT COALESCE(SUM(amount),0) FROM financial_ledger WHERE type='charge' AND status IN ('unsettled','due')"));
    final sessionsToday = _firstInt(await db.rawQuery(
        'SELECT COUNT(*) FROM treatment_sessions WHERE date(completed_at)=?',
        [today]));
    final patientsTotal = _firstInt(await db.rawQuery('SELECT COUNT(*) FROM patients'));
    final waiting = _firstInt(await db.rawQuery(
        "SELECT COUNT(*) FROM visits_queue WHERE queue_date=? AND status='waiting'",
        [today]));
    return {
      'collected': collected,
      'charged': chargedToday,
      'outstanding': outstanding,
      'sessions': sessionsToday,
      'patients': patientsTotal,
      'waiting': waiting,
    };
  }

  Future<bool> isCashLockedToday() async {
    final today = _dayKey(DateTime.now());
    final value = await getMeta('cash_locked_date');
    return value == today;
  }

  Future<List<Map<String, Object?>>> unsettledToday() =>
      unsettledCharges(todayOnly: true);

  Future<bool> lockDailyCash() async {
    final blocking = await unsettledCharges(todayOnly: true);
    if (blocking.isNotEmpty) return false;
    await setMeta('cash_locked_date', _dayKey(DateTime.now()));
    await setMeta('cash_locked_at', DateTime.now().toIso8601String());
    return true;
  }

  Future<void> unlockDailyCash() async {
    await _require.delete('app_meta', where: 'key = ?', whereArgs: ['cash_locked_date']);
  }

  // -------------------------------------------------------------------- meta
  Future<String?> getMeta(String key) async {
    final rows =
        await _require.query('app_meta', where: 'key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> setMeta(String key, String value) async {
    await _require.insert(
      'app_meta',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // --------------------------------------------------------- custom protocols
  Future<List<Map<String, Object?>>> customProtocols() {
    return _require.query('custom_protocols', orderBy: 'created_at DESC');
  }

  Future<int> addCustomProtocol(Map<String, Object?> data) {
    return _require.insert('custom_protocols', data);
  }

  Future<void> deleteCustomProtocol(int id) {
    return _require.delete('custom_protocols', where: 'id = ?', whereArgs: [id]);
  }

  // ------------------------------------------------------------------ research
  Future<List<Map<String, Object?>>> researchRows() {
    return _require.query('research_analytics', orderBy: 'completed_at ASC');
  }

  Future<String> exportResearchCsv() async {
    final rows = await researchRows();
    const headers = [
      'patient_ref',
      'age',
      'gender',
      'diagnosis',
      'protocol_id',
      'modality',
      'session_no',
      'pain_before',
      'pain_after',
      'rom',
      'recovery_pct',
      'completed_at',
    ];
    final b = StringBuffer()..writeln(headers.join(','));
    for (final r in rows) {
      b.writeln(headers
          .map((h) => _csvCell(r[h]))
          .join(','));
    }
    return b.toString();
  }

  Future<String> exportResearchJson() async {
    final rows = await researchRows();
    final cleaned = rows.map((r) {
      return {
        'patient_ref': r['patient_ref'],
        'age': r['age'],
        'gender': r['gender'],
        'diagnosis': r['diagnosis'],
        'protocol_id': r['protocol_id'],
        'modality': r['modality'],
        'session_no': r['session_no'],
        'pain_before': r['pain_before'],
        'pain_after': r['pain_after'],
        'rom': r['rom'],
        'recovery_pct': r['recovery_pct'],
        'completed_at': r['completed_at'],
      };
    }).toList();
    return const JsonEncoder.withIndent('  ').convert(cleaned);
  }

  String _csvCell(Object? value) {
    final s = value == null ? '' : value.toString();
    if (s.contains(',') || s.contains('"') || s.contains('\n')) {
      return '"${s.replaceAll('"', '""')}"';
    }
    return s;
  }

  // ------------------------------------------------------------- backup/restore
  Future<String> buildBackupJson() async {
    final data = <String, Object?>{};
    for (final table in kDbTables) {
      data[table] = await _require.query(table);
    }
    return const JsonEncoder.withIndent('  ').convert({
      'app': 'alshefa_physio',
      'schema': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'tables': data,
    });
  }

  Future<String?> autoBackup() async {
    try {
      final json = await buildBackupJson();
      final stamp = DateTime.now()
          .toIso8601String()
          .split('.')
          .first
          .replaceAll(':', '-');
      final path = await saveBackupToDisk(json, 'alshefa_backup_$stamp.json');
      await setMeta('last_backup_at', DateTime.now().toIso8601String());
      if (path != null) await setMeta('last_backup_path', path);
      return path;
    } catch (_) {
      return null;
    }
  }

  Future<void> restoreBackupJson(String raw) async {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) throw const FormatException('Invalid backup file.');
    final tables = decoded['tables'];
    if (tables is! Map) throw const FormatException('Backup has no tables.');
    final db = _require;
    await db.transaction((txn) async {
      for (final table in kDbTables) {
        await txn.delete(table);
      }
      for (final table in kDbTables) {
        final rows = tables[table];
        if (rows is List) {
          for (final row in rows) {
            if (row is Map) {
              await txn.insert(table, Map<String, Object?>.from(row));
            }
          }
        }
      }
    });
  }

  String encryptText(String plain) {
    final key = _hashSecret(encryptionSecret);
    final iv = _randomBytes(16);
    final cipher = CBCBlockCipher(AESEngine())
      ..init(true, ParametersWithIV(KeyParameter(key), iv));
    final input = utf8.encode(plain);
    final padLen = 16 - (input.length % 16);
    final padded = Uint8List(input.length + padLen);
    padded.setRange(0, input.length, input);
    for (var i = input.length; i < padded.length; i++) {
      padded[i] = padLen;
    }
    final out = Uint8List(padded.length);
    for (var off = 0; off < padded.length; off += 16) {
      cipher.processBlock(padded, off, out, off);
    }
    final combined = Uint8List(iv.length + out.length);
    combined.setRange(0, iv.length, iv);
    combined.setRange(iv.length, combined.length, out);
    return base64Encode(combined);
  }

  String decryptText(String encoded) {
    final combined = base64Decode(encoded);
    if (combined.length <= 16) throw const FormatException('Cipher too short.');
    final iv = combined.sublist(0, 16);
    final body = combined.sublist(16);
    final cipher = CBCBlockCipher(AESEngine())
      ..init(false, ParametersWithIV(KeyParameter(_hashSecret(encryptionSecret)), iv));
    final out = Uint8List(body.length);
    for (var off = 0; off < body.length; off += 16) {
      cipher.processBlock(body, off, out, off);
    }
    final padLen = out.last;
    final end = out.length - (padLen > 0 && padLen <= 16 ? padLen : 0);
    return utf8.decode(out.sublist(0, end));
  }

  Uint8List _hashSecret(String secret) {
    final digest = SHA256Digest();
    final input = utf8.encode(secret);
    digest.update(input, 0, input.length);
    final out = Uint8List(32);
    digest.doFinal(out, 0);
    return out;
  }

  Uint8List _randomBytes(int length) {
    final rnd = Random.secure();
    return Uint8List.fromList(
        List<int>.generate(length, (_) => rnd.nextInt(256)));
  }

  Future<Map<String, Object?>> syncToAspcenter({
    required String endpoint,
    String? deviceId,
  }) async {
    if (endpoint.trim().isEmpty) {
      return {'ok': false, 'message': 'No aspcenter endpoint configured.'};
    }
    try {
      final payload = await buildBackupJson();
      final encrypted = encryptText(payload);
      final response = await http
          .post(
            Uri.parse(endpoint.trim()),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'app': 'alshefa_physio',
              'device': deviceId ?? 'alshefa-device',
              'encrypted': true,
              'payload': encrypted,
              'sent_at': DateTime.now().toIso8601String(),
            }),
          )
          .timeout(const Duration(seconds: 20));
      return {
        'ok': response.statusCode >= 200 && response.statusCode < 300,
        'status': response.statusCode,
        'message': response.reasonPhrase ?? 'Synced',
      };
    } catch (e) {
      return {'ok': false, 'message': 'Sync failed: $e'};
    }
  }

  String _dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
