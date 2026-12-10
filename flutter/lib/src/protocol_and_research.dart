import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'app_engine.dart';
import 'core_db.dart';
import 'theme_hud_papyrus.dart';

Map<String, String> _text2(dynamic v) {
  if (v is Map) {
    return {
      'en': textOr(v['en']),
      'bn': textOr(v['bn']),
    };
  }
  return {'en': textOr(v), 'bn': ''};
}

List<Map<String, dynamic>> _list(dynamic v) {
  if (v is List) {
    return v
        .map((e) => e is Map ? e.cast<String, dynamic>() : {'en': textOr(e)})
        .toList();
  }
  return const [];
}

Map<String, dynamic> _customToProtocol(Map<String, Object?> c) {
  return {
    'id': 'custom_${c['id']}',
    'title_en': textOr(c['title_en'], 'Custom Protocol'),
    'title_bn': textOr(c['title_bn']),
    'diagnosis': textOr(c['diagnosis']),
    'default_fee': 0,
    'is_custom': true,
    'db_id': c['id'],
    'image_base64': c['image_base64'],
    'overview': {'en': textOr(c['overview']), 'bn': ''},
    'exercises': _listFromText(c['exercises']),
    'modalities': _modalFromText(c['modalities']),
    'red_flags': _flagsFromText(c['red_flags']),
    'home_chart': {'en': textOr(c['home_chart']), 'bn': ''},
  };
}

List<Map<String, dynamic>> _listFromText(Object? v) {
  final raw = textOr(v).trim();
  if (raw.isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      return decoded
          .map((e) => e is Map ? e.cast<String, dynamic>() : <String, dynamic>{})
          .toList();
    }
  } catch (_) {}
  return raw
      .split('\n')
      .where((l) => l.trim().isNotEmpty)
      .map((l) => {
            'title_en': l.trim(),
            'title_bn': '',
            'protocol_en': '',
            'protocol_bn': '',
            'dose': '',
          })
      .toList();
}

List<Map<String, dynamic>> _modalFromText(Object? v) {
  final raw = textOr(v).trim();
  if (raw.isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      return decoded
          .map((e) => e is Map ? e.cast<String, dynamic>() : <String, dynamic>{})
          .toList();
    }
  } catch (_) {}
  return raw
      .split('\n')
      .where((l) => l.trim().isNotEmpty)
      .map((l) => {
            'name': l.trim(),
            'settings': '',
            'electrode_en': '',
            'electrode_bn': '',
          })
      .toList();
}

List<Map<String, dynamic>> _flagsFromText(Object? v) {
  final raw = textOr(v).trim();
  if (raw.isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      return decoded
          .map((e) => e is Map ? e.cast<String, dynamic>() : <String, dynamic>{})
          .toList();
    }
  } catch (_) {}
  return raw
      .split('\n')
      .where((l) => l.trim().isNotEmpty)
      .map((l) => {'en': l.trim(), 'bn': ''})
      .toList();
}

// ========================================================== PROTOCOL LIBRARY
class ProtocolLibraryPage extends StatefulWidget {
  const ProtocolLibraryPage({super.key});

  @override
  State<ProtocolLibraryPage> createState() => _ProtocolLibraryPageState();
}

class _ProtocolLibraryPageState extends State<ProtocolLibraryPage> {
  Future<List<Map<String, dynamic>>>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load(AppScope.of(context));
  }

  Future<List<Map<String, dynamic>>> _load(AppController app) async {
    final protocols = <Map<String, dynamic>>[];
    try {
      final raw = await rootBundle.loadString('assets/protocols.json');
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['protocols'] is List) {
        for (final p in decoded['protocols'] as List) {
          if (p is Map) protocols.add(p.cast<String, dynamic>());
        }
      }
    } catch (_) {}
    final custom = await app.db.customProtocols();
    for (final c in custom) {
      protocols.add(_customToProtocol(c));
    }
    return protocols;
  }

  void _reload(AppController app) {
    setState(() => _future = _load(app));
  }

  Future<void> _addCustom(AppController app) async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => _AddProtocolDialog(controller: app),
    );
    if (created == true) _reload(app);
  }

  Future<void> _delete(AppController app, Map<String, dynamic> p) async {
    final id = p['db_id'];
    if (id == null) return;
    await app.db.deleteCustomProtocol(numOr(id).toInt());
    _reload(app);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = app.config.palette;
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        final protocols = snap.data ?? const <Map<String, dynamic>>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: HudButton(
                    label: 'Add Custom Chapter',
                    icon: Icons.add,
                    style: HudButtonStyle.gold,
                    onPressed: app.isTherapist
                        ? null
                        : () => _addCustom(app),
                  ),
                ),
                const SizedBox(width: 10),
                HudButton(
                  label: 'Refresh',
                  icon: Icons.refresh,
                  style: HudButtonStyle.ghost,
                  onPressed: () => _reload(app),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (!snap.hasData)
              const Padding(
                padding: EdgeInsets.all(30),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (protocols.isEmpty)
              const PapyrusCard(
                child: EmptyState(message: 'No clinical chapters yet.'),
              )
            else
              ...protocols.map((proto) {
                final isCustom = proto['is_custom'] == true;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: PapyrusCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(9),
                                color: p.hudTeal.withValues(alpha: 0.14),
                                border: Border.all(
                                    color: p.hudTeal.withValues(alpha: 0.4)),
                              ),
                              child: Icon(
                                isCustom ? Icons.auto_stories : Icons.menu_book,
                                size: 18,
                                color: p.hudTeal,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    textOr(proto['title_en']),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: p.ink,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800),
                                  ),
                                  Text(
                                    textOr(proto['title_bn'],
                                        textOr(proto['diagnosis'])),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: p.inkSoft, fontSize: 10.5),
                                  ),
                                ],
                              ),
                            ),
                            StatusChip(
                              label: isCustom ? 'CUSTOM' : 'BUILT-IN',
                              color: isCustom ? p.gold : p.okGreen,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          textOr(proto['diagnosis']),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: p.inkSoft, fontSize: 11, height: 1.35),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            HudButton(
                              label: 'Open Chapter',
                              icon: Icons.arrow_forward_rounded,
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ProtocolDetailPage(
                                    controller: app,
                                    protocol: proto,
                                  ),
                                ),
                              ),
                            ),
                            const Spacer(),
                            if (isCustom && !app.isTherapist)
                              HudButton(
                                label: 'Delete',
                                icon: Icons.delete_outline,
                                style: HudButtonStyle.danger,
                                onPressed: () => _delete(app, proto),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        );
      },
    );
  }
}

class ProtocolDetailPage extends StatelessWidget {
  final AppController controller;
  final Map<String, dynamic> protocol;

  const ProtocolDetailPage({
    super.key,
    required this.controller,
    required this.protocol,
  });

  @override
  Widget build(BuildContext context) {
    final p = controller.config.palette;
    final tabs = const [
      Tab(text: 'Overview'),
      Tab(text: 'Exercises'),
      Tab(text: 'EMS / IFT / UST'),
      Tab(text: 'Red Flags'),
      Tab(text: 'Home Chart'),
    ];
    return Scaffold(
      backgroundColor: p.canvasDark,
      appBar: AppBar(
        backgroundColor: p.canvasTeal,
        iconTheme: IconThemeData(color: p.gold),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              textOr(protocol['title_en']),
              style: TextStyle(
                  color: p.papyrus,
                  fontSize: 14,
                  fontWeight: FontWeight.w800),
            ),
            Text(
              textOr(protocol['title_bn']),
              style: TextStyle(color: p.hudCyan, fontSize: 10.5),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(2),
          child: Container(height: 2, color: p.gold.withValues(alpha: 0.7)),
        ),
      ),
      body: SafeArea(
        child: DefaultTabController(
          length: tabs.length,
          child: Column(
            children: [
              Container(
                color: p.canvasTeal.withValues(alpha: 0.6),
                child: TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  indicatorColor: p.gold,
                  labelColor: p.gold,
                  unselectedLabelColor: p.hudCyan,
                  labelStyle: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w700),
                  tabs: tabs,
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _OverviewTab(protocol: protocol),
                    _ExercisesTab(protocol: protocol),
                    _ModalitiesTab(protocol: protocol),
                    _RedFlagsTab(protocol: protocol),
                    _HomeChartTab(protocol: protocol),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OverviewTab extends StatelessWidget {
  final Map<String, dynamic> protocol;
  const _OverviewTab({required this.protocol});

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    final overview = _text2(protocol['overview']);
    final image = protocol['image_base64'];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (image is String && image.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  base64Decode(image),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          PapyrusCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionLabel('Clinical Overview',
                    trailing: textOr(protocol['diagnosis'])),
                const SizedBox(height: 10),
                Text(
                  overview['en']!,
                  style: TextStyle(
                      color: p.ink, fontSize: 12.5, height: 1.5),
                ),
                if (overview['bn']!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Divider(color: p.gold.withValues(alpha: 0.4)),
                  const SizedBox(height: 8),
                  Text(
                    overview['bn']!,
                    style: TextStyle(
                        color: p.inkSoft, fontSize: 12.5, height: 1.6),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExercisesTab extends StatelessWidget {
  final Map<String, dynamic> protocol;
  const _ExercisesTab({required this.protocol});

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    final items = _list(protocol['exercises']);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          if (items.isEmpty)
            const PapyrusCard(child: EmptyState(message: 'No exercises listed.')),
          ...items.asMap().entries.map((entry) {
            final e = entry.value;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PapyrusCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 12,
                          backgroundColor: p.hudTeal,
                          child: Text(
                            '${entry.key + 1}',
                            style: TextStyle(
                                color: p.papyrus,
                                fontSize: 11,
                                fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            textOr(e['title_en']),
                            style: TextStyle(
                                color: p.ink,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800),
                          ),
                        ),
                        if (textOr(e['dose']).isNotEmpty)
                          StatusChip(
                            label: textOr(e['dose']),
                            color: p.gold,
                            icon: Icons.repeat,
                          ),
                      ],
                    ),
                    if (textOr(e['protocol_en']).isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(textOr(e['protocol_en']),
                          style: TextStyle(
                              color: p.inkSoft,
                              fontSize: 12,
                              height: 1.45)),
                    ],
                    if (textOr(e['protocol_bn']).isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(textOr(e['protocol_bn']),
                          style: TextStyle(
                              color: p.inkSoft,
                              fontSize: 11.5,
                              height: 1.6)),
                    ],
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _ModalitiesTab extends StatelessWidget {
  final Map<String, dynamic> protocol;
  const _ModalitiesTab({required this.protocol});

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    final items = _list(protocol['modalities']);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          if (items.isEmpty)
            const PapyrusCard(
                child: EmptyState(message: 'No modality settings listed.')),
          ...items.map((e) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PapyrusCard(
                  borderColor: p.hudCyan,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.bolt, color: p.hudCyan, size: 16),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              textOr(e['name']),
                              style: TextStyle(
                                  color: p.ink,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (textOr(e['settings']).isNotEmpty)
                        _kv(context, 'Settings', textOr(e['settings'])),
                      if (textOr(e['electrode_en']).isNotEmpty)
                        _kv(context, 'Electrode (EN)',
                            textOr(e['electrode_en'])),
                      if (textOr(e['electrode_bn']).isNotEmpty)
                        _kv(context, 'Electrode (বাংলা)',
                            textOr(e['electrode_bn'])),
                    ],
                  ),
                ),
              )),
        ],
      ),
    );
  }

  Widget _kv(BuildContext context, String k, String v) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(k.toUpperCase(),
              style: TextStyle(
                  color: p.gold,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1)),
          const SizedBox(height: 2),
          Text(v,
              style:
                  TextStyle(color: p.inkSoft, fontSize: 11.5, height: 1.5)),
        ],
      ),
    );
  }
}

class _RedFlagsTab extends StatelessWidget {
  final Map<String, dynamic> protocol;
  const _RedFlagsTab({required this.protocol});

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    final items = _list(protocol['red_flags']);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          if (items.isEmpty)
            const PapyrusCard(child: EmptyState(message: 'No red flags listed.')),
          ...items.map((e) {
            final en = textOr(e['en'], textOr(e['text']));
            final bn = textOr(e['bn']);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PapyrusCard(
                borderColor: p.alertRed,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.warning_amber_rounded,
                        color: p.alertRed, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(en,
                              style: TextStyle(
                                  color: p.ink,
                                  fontSize: 12,
                                  height: 1.45,
                                  fontWeight: FontWeight.w600)),
                          if (bn.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Text(bn,
                                style: TextStyle(
                                    color: p.inkSoft,
                                    fontSize: 11.5,
                                    height: 1.55)),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _HomeChartTab extends StatelessWidget {
  final Map<String, dynamic> protocol;
  const _HomeChartTab({required this.protocol});

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    final chart = _text2(protocol['home_chart']);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: PapyrusCard(
        borderColor: p.okGreen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionLabel('Shareable Home Chart',
                trailing: 'PATIENT COPY', color: p.okGreen),
            const SizedBox(height: 10),
            Text(chart['en']!,
                style: TextStyle(color: p.ink, fontSize: 12.5, height: 1.55)),
            if (chart['bn']!.isNotEmpty) ...[
              const SizedBox(height: 12),
              Divider(color: p.gold.withValues(alpha: 0.4)),
              const SizedBox(height: 8),
              Text(chart['bn']!,
                  style:
                      TextStyle(color: p.inkSoft, fontSize: 12.5, height: 1.65)),
            ],
            const SizedBox(height: 14),
            HudButton(
              label: 'Copy Home Chart',
              icon: Icons.copy,
              style: HudButtonStyle.primary,
              expand: true,
              onPressed: () {
                final text =
                    '${chart['en']}\n\n${chart['bn']}';
                Clipboard.setData(ClipboardData(text: text));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Home chart copied.')),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _AddProtocolDialog extends StatefulWidget {
  final AppController controller;
  const _AddProtocolDialog({required this.controller});

  @override
  State<_AddProtocolDialog> createState() => _AddProtocolDialogState();
}

class _AddProtocolDialogState extends State<_AddProtocolDialog> {
  final _titleEn = TextEditingController();
  final _titleBn = TextEditingController();
  final _diagnosis = TextEditingController();
  final _overview = TextEditingController();
  final _exercises = TextEditingController();
  final _modalities = TextEditingController();
  final _redFlags = TextEditingController();
  final _homeChart = TextEditingController();
  String? _imageBase64;
  bool _saving = false;

  @override
  void dispose() {
    _titleEn.dispose();
    _titleBn.dispose();
    _diagnosis.dispose();
    _overview.dispose();
    _exercises.dispose();
    _modalities.dispose();
    _redFlags.dispose();
    _homeChart.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Select chapter image',
        type: FileType.image,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() => _imageBase64 = base64Encode(bytes));
    } catch (_) {}
  }

  Future<void> _save() async {
    if (_titleEn.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      final exercises = _exercises.text
          .split('\n')
          .where((l) => l.trim().isNotEmpty)
          .map((l) => {
                'title_en': l.trim(),
                'title_bn': '',
                'protocol_en': '',
                'protocol_bn': '',
                'dose': '',
              })
          .toList();
      final modalities = _modalities.text
          .split('\n')
          .where((l) => l.trim().isNotEmpty)
          .map((l) => {
                'name': l.trim(),
                'settings': '',
                'electrode_en': '',
                'electrode_bn': '',
              })
          .toList();
      final flags = _redFlags.text
          .split('\n')
          .where((l) => l.trim().isNotEmpty)
          .map((l) => {'en': l.trim(), 'bn': ''})
          .toList();
      await widget.controller.db.addCustomProtocol({
        'title_en': _titleEn.text.trim(),
        'title_bn': _titleBn.text.trim(),
        'diagnosis': _diagnosis.text.trim(),
        'overview': _overview.text.trim(),
        'exercises': jsonEncode(exercises),
        'modalities': jsonEncode(modalities),
        'red_flags': jsonEncode(flags),
        'home_chart': _homeChart.text.trim(),
        'image_base64': _imageBase64,
        'created_at': DateTime.now().toIso8601String(),
      });
      widget.controller.refresh();
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.controller.config.palette;
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
        child: HudFrame(
          color: p.gold,
          glow: true,
          fill: LinearGradient(colors: [p.papyrus, p.papyrusAlt]),
          padding: const EdgeInsets.all(16),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                SectionLabel('New Custom Chapter',
                    trailing: widget.controller.roleDef.label),
                const SizedBox(height: 12),
                HudTextField(controller: _titleEn, label: 'Title (English) *'),
                const SizedBox(height: 8),
                HudTextField(controller: _titleBn, label: 'Title (বাংলা)'),
                const SizedBox(height: 8),
                HudTextField(controller: _diagnosis, label: 'Diagnosis'),
                const SizedBox(height: 8),
                HudTextField(
                    controller: _overview,
                    label: 'Overview',
                    maxLines: 3),
                const SizedBox(height: 8),
                HudTextField(
                    controller: _exercises,
                    label: 'Exercises (one per line)',
                    maxLines: 3,
                    hint: 'Ankle pumps 3x20'),
                const SizedBox(height: 8),
                HudTextField(
                    controller: _modalities,
                    label: 'Modalities / Electrode (one per line)',
                    maxLines: 3),
                const SizedBox(height: 8),
                HudTextField(
                    controller: _redFlags,
                    label: 'Red Flags (one per line)',
                    maxLines: 3),
                const SizedBox(height: 8),
                HudTextField(
                    controller: _homeChart,
                    label: 'Home Chart',
                    maxLines: 3),
                const SizedBox(height: 10),
                Row(
                  children: [
                    HudButton(
                      label: _imageBase64 == null
                          ? 'Attach Image'
                          : 'Image Attached',
                      icon: Icons.image_outlined,
                      style: HudButtonStyle.ghost,
                      onPressed: _pickImage,
                    ),
                    const SizedBox(width: 10),
                    if (_imageBase64 != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.memory(base64Decode(_imageBase64!),
                            width: 46, height: 46, fit: BoxFit.cover),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: HudButton(
                        label: 'Cancel',
                        style: HudButtonStyle.ghost,
                        onPressed: () => Navigator.pop(context, false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: HudButton(
                        label: _saving ? 'Saving...' : 'Save Chapter',
                        icon: Icons.save_outlined,
                        style: HudButtonStyle.gold,
                        onPressed: _saving ? null : _save,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================ RESEARCH LAB
class ResearchLabPage extends StatefulWidget {
  const ResearchLabPage({super.key});

  @override
  State<ResearchLabPage> createState() => _ResearchLabPageState();
}

class _ResearchLabPageState extends State<ResearchLabPage> {
  Future<_ResearchData>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load(AppScope.of(context));
  }

  Future<_ResearchData> _load(AppController app) async {
    final rows = await app.db.researchRows();
    final sessions = await app.db.sessionsAll();
    return _ResearchData(rows: rows, sessions: sessions);
  }

  void _reload(AppController app) {
    setState(() => _future = _load(app));
  }

  Future<void> _exportCsv(AppController app) async {
    final csv = await app.db.exportResearchCsv();
    await Clipboard.setData(ClipboardData(text: csv));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Anonymized CSV copied to clipboard.')),
    );
  }

  Future<void> _exportJson(AppController app) async {
    final json = await app.db.exportResearchJson();
    await Clipboard.setData(ClipboardData(text: json));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Anonymized JSON copied to clipboard.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = app.config.palette;
    return FutureBuilder<_ResearchData>(
      future: _future,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Padding(
            padding: EdgeInsets.all(30),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final data = snap.data!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: MetricCard(
                    label: 'Sessions',
                    value: '${data.sessions.length}',
                    icon: Icons.medical_services_outlined,
                    accent: p.hudTeal,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricCard(
                    label: 'Avg Recovery',
                    value: '${data.avgRecovery.toStringAsFixed(0)}%',
                    icon: Icons.trending_up,
                    accent: p.okGreen,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricCard(
                    label: 'Drop-out',
                    value: '${data.dropoutRate.toStringAsFixed(0)}%',
                    icon: Icons.logout,
                    accent: p.alertRed,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _ChartSection(
              title: 'Recovery Speed by Protocol',
              subtitle: 'Average recovery % per clinical protocol',
              data: data.byProtocol,
              color: p.hudTeal,
            ),
            _ChartSection(
              title: 'Modality Performance',
              subtitle: 'EMS vs IFT vs UST vs Faradic — average recovery %',
              data: data.byModality,
              color: p.hudCyan,
            ),
            _ChartSection(
              title: 'Revenue by Condition',
              subtitle: 'Top revenue-generating diagnoses',
              data: data.revenueByDiagnosis,
              color: p.gold,
              money: app.config.currencySymbol,
            ),
            _ChartSection(
              title: 'Rush-Hour Traffic',
              subtitle: 'Sessions by hour of day',
              data: data.rushHours,
              color: p.okGreen,
            ),
            PapyrusCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionLabel('Recovery Trend', trailing: 'BY SESSION #'),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 130,
                    child: CustomPaint(
                      painter: _TrendPainter(
                        data.trend,
                        p.hudTeal,
                        p.gold,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Average recovery percentage across successive sessions.',
                    style: TextStyle(color: p.inkSoft, fontSize: 10.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            PapyrusCard(
              borderColor: p.gold,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionLabel('Anonymized Thesis Export',
                      trailing: '${data.rows.length} RECORDS'),
                  const SizedBox(height: 8),
                  Text(
                    'Names and phone numbers are stripped. Age, gender, diagnosis, protocol, sessions and recovery are preserved.',
                    style: TextStyle(
                        color: p.inkSoft, fontSize: 11.5, height: 1.4),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: HudButton(
                          label: 'Export CSV',
                          icon: Icons.table_chart_outlined,
                          style: HudButtonStyle.gold,
                          onPressed: () => _exportCsv(app),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: HudButton(
                          label: 'Export JSON',
                          icon: Icons.data_object,
                          style: HudButtonStyle.primary,
                          onPressed: () => _exportJson(app),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                onPressed: () => _reload(app),
                icon: Icon(Icons.refresh, size: 15, color: p.hudCyan),
                label: Text('Refresh analytics',
                    style: TextStyle(color: p.hudCyan, fontSize: 11.5)),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _BarDatum {
  final String label;
  final double value;
  const _BarDatum(this.label, this.value);
}

class _ResearchData {
  final List<Map<String, Object?>> rows;
  final List<Map<String, Object?>> sessions;

  _ResearchData({required this.rows, required this.sessions});

  double get avgRecovery {
    if (rows.isEmpty) return 0;
    final sum = rows.fold<num>(0, (a, r) => a + numOr(r['recovery_pct']));
    return sum / rows.length;
  }

  double get dropoutRate {
    if (sessions.isEmpty) return 0;
    final counts = <String, int>{};
    for (final s in sessions) {
      final id = textOr(s['patient_id']);
      counts[id] = (counts[id] ?? 0) + 1;
    }
    if (counts.isEmpty) return 0;
    final dropouts = counts.values.where((c) => c <= 1).length;
    return dropouts / counts.length * 100;
  }

  List<_BarDatum> get byProtocol {
    final map = <String, List<double>>{};
    for (final r in rows) {
      final key = textOr(r['protocol_id'], 'unknown');
      map.putIfAbsent(key, () => []).add(numOr(r['recovery_pct']).toDouble());
    }
    return _avg(map);
  }

  List<_BarDatum> get byModality {
    final map = <String, List<double>>{};
    for (final r in rows) {
      final key = textOr(r['modality'], 'unknown');
      map.putIfAbsent(key, () => []).add(numOr(r['recovery_pct']).toDouble());
    }
    return _avg(map);
  }

  List<_BarDatum> get revenueByDiagnosis {
    final map = <String, double>{};
    for (final s in sessions) {
      final key = textOr(s['patient_diagnosis'], 'Unknown');
      map[key] = (map[key] ?? 0) + numOr(s['fee']).toDouble();
    }
    final list = map.entries.map((e) => _BarDatum(e.key, e.value)).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return list.take(6).toList();
  }

  List<_BarDatum> get rushHours {
    final map = <String, double>{};
    for (final s in sessions) {
      final d = DateTime.tryParse(textOr(s['completed_at']));
      if (d == null) continue;
      final key = '${d.hour.toString().padLeft(2, '0')}:00';
      map[key] = (map[key] ?? 0) + 1;
    }
    final list = map.entries.map((e) => _BarDatum(e.key, e.value)).toList()
      ..sort((a, b) => a.label.compareTo(b.label));
    return list;
  }

  List<double> get trend {
    final map = <int, List<double>>{};
    for (final r in rows) {
      final n = numOr(r['session_no']).toInt();
      map.putIfAbsent(n, () => []).add(numOr(r['recovery_pct']).toDouble());
    }
    final keys = map.keys.toList()..sort();
    return keys
        .map((k) => map[k]!.reduce((a, b) => a + b) / map[k]!.length)
        .toList();
  }

  List<_BarDatum> _avg(Map<String, List<double>> map) {
    final list = map.entries
        .map((e) => _BarDatum(
            e.key, e.value.reduce((a, b) => a + b) / e.value.length))
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return list.take(6).toList();
  }
}

class _ChartSection extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<_BarDatum> data;
  final Color color;
  final String? money;

  const _ChartSection({
    required this.title,
    required this.subtitle,
    required this.data,
    required this.color,
    this.money,
  });

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    final max = data.isEmpty
        ? 1.0
        : data.map((d) => d.value).reduce((a, b) => a > b ? a : b);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PapyrusCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionLabel(title, trailing: '${data.length} SERIES'),
            const SizedBox(height: 2),
            Text(subtitle,
                style: TextStyle(color: p.inkSoft, fontSize: 10.5)),
            const SizedBox(height: 12),
            if (data.isEmpty)
              Text('No data yet.',
                  style: TextStyle(color: p.inkSoft, fontSize: 11.5))
            else
              ...data.map((d) {
                final ratio = max <= 0 ? 0.0 : (d.value / max).clamp(0.0, 1.0);
                final valueText = money == null
                    ? d.value.toStringAsFixed(0)
                    : '$money${d.value.toStringAsFixed(0)}';
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _pretty(d.label),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: p.ink,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text(valueText,
                              style: TextStyle(
                                  color: color,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800)),
                        ],
                      ),
                      const SizedBox(height: 3),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LayoutBuilder(
                          builder: (context, c) => Stack(
                            children: [
                              Container(
                                height: 7,
                                color: color.withValues(alpha: 0.12),
                              ),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 400),
                                height: 7,
                                width: c.maxWidth * ratio,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(colors: [
                                    color.withValues(alpha: 0.7),
                                    color,
                                  ]),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  String _pretty(String raw) {
    final cleaned = raw.replaceAll('_', ' ');
    return cleaned.isEmpty
        ? 'Unknown'
        : cleaned[0].toUpperCase() + cleaned.substring(1);
  }
}

class _TrendPainter extends CustomPainter {
  final List<double> values;
  final Color line;
  final Color dot;

  _TrendPainter(this.values, this.line, this.dot);

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = line.withValues(alpha: 0.14)
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    if (values.length < 2) {
      final tp = TextPainter(
        text: TextSpan(
          text: 'Need at least 2 sessions',
          style: TextStyle(color: line.withValues(alpha: 0.6), fontSize: 11),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas,
          Offset((size.width - tp.width) / 2, (size.height - tp.height) / 2));
      return;
    }
    final maxV = values.reduce((a, b) => a > b ? a : b).clamp(1.0, 100.0);
    final path = Path();
    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height - (values[i] / maxV) * (size.height - 8) - 4;
      points.add(Offset(x, y));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [line.withValues(alpha: 0.28), line.withValues(alpha: 0.0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    for (final pt in points) {
      canvas.drawCircle(pt, 3.2, Paint()..color = dot);
      canvas.drawCircle(
          pt,
          3.2,
          Paint()
            ..color = const Color(0xFF1F2421)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1);
    }
  }

  @override
  bool shouldRepaint(covariant _TrendPainter old) =>
      old.values != values || old.line != line || old.dot != dot;
}
