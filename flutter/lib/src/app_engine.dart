import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'core_db.dart';
import 'protocol_and_research.dart';
import 'theme_hud_papyrus.dart';

const List<String> kModalities = [
  'EMS',
  'Surged Faradic',
  'IFT',
  'UST',
  'TENS',
  'Traction',
  'Manual Therapy',
  'Exercise Therapy',
];

class RoleDef {
  final String key;
  final String label;
  final String labelBn;
  final String pin;
  final List<String> permissions;

  const RoleDef({
    required this.key,
    required this.label,
    required this.labelBn,
    required this.pin,
    required this.permissions,
  });

  factory RoleDef.fromMap(String key, Map<String, dynamic> m) => RoleDef(
        key: key,
        label: textOr(m['label'], key.toUpperCase()),
        labelBn: textOr(m['label_bn']),
        pin: textOr(m['pin'], '0000'),
        permissions: (m['permissions'] as List? ?? const [])
            .map((e) => e.toString())
            .toList(),
      );
}

class DashboardItem {
  final String id;
  final String title;
  final String titleBn;
  final String icon;
  final String module;
  final List<String> roles;

  const DashboardItem({
    required this.id,
    required this.title,
    required this.titleBn,
    required this.icon,
    required this.module,
    required this.roles,
  });

  factory DashboardItem.fromMap(Map<String, dynamic> m) => DashboardItem(
        id: textOr(m['id']),
        title: textOr(m['title']),
        titleBn: textOr(m['title_bn']),
        icon: textOr(m['icon'], 'dashboard'),
        module: textOr(m['module']),
        roles:
            (m['roles'] as List? ?? const []).map((e) => e.toString()).toList(),
      );
}

class AppConfig {
  final String appName;
  final String appNameBn;
  final Palette palette;
  final num defaultFee;
  final num assessmentFee;
  final String currencySymbol;
  final String aspcenterEndpoint;
  final bool syncEnabled;
  final Map<String, RoleDef> roles;
  final List<DashboardItem> dashboardItems;

  const AppConfig({
    required this.appName,
    required this.appNameBn,
    required this.palette,
    required this.defaultFee,
    required this.assessmentFee,
    required this.currencySymbol,
    required this.aspcenterEndpoint,
    required this.syncEnabled,
    required this.roles,
    required this.dashboardItems,
  });

  factory AppConfig.fromMap(Map<String, dynamic> m) {
    final app = (m['app'] as Map?)?.cast<String, dynamic>() ?? const {};
    final fees = (m['fees'] as Map?)?.cast<String, dynamic>() ?? const {};
    final sync = (m['sync'] as Map?)?.cast<String, dynamic>() ?? const {};
    final rolesRaw = (m['roles'] as Map?)?.cast<String, dynamic>() ?? const {};
    final items = (m['dashboard_items'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => DashboardItem.fromMap(e.cast<String, dynamic>()))
        .toList();
    return AppConfig(
      appName: textOr(app['name'], 'Al-Shefa Physiotherapy Center'),
      appNameBn: textOr(app['name_bn'], 'আল-শেফা ফিজিওথেরাপি সেন্টার'),
      palette: Palette.fromJson((m['theme'] as Map?)?.cast<String, dynamic>()),
      defaultFee: numOr(fees['default_session_fee'], 250),
      assessmentFee: numOr(fees['assessment_fee'], 500),
      currencySymbol: textOr(fees['symbol'], '৳'),
      aspcenterEndpoint: textOr(sync['aspcenter_endpoint']),
      syncEnabled: sync['enabled'] == true,
      roles: rolesRaw.map((k, v) => MapEntry(
          k, RoleDef.fromMap(k, (v as Map).cast<String, dynamic>()))),
      dashboardItems: items,
    );
  }

  String money(num value) => AppTheme.money(value, currencySymbol);
}

class AppController extends ChangeNotifier {
  final AppConfig config;
  final CoreDb db;
  final List<Map<String, dynamic>> protocols;

  String role = 'admin';
  int version = 0;
  void Function(String moduleId)? moduleNavigator;

  AppController({
    required this.config,
    required this.db,
    required this.protocols,
  });

  RoleDef get roleDef =>
      config.roles[role] ??
      const RoleDef(
          key: 'admin',
          label: 'ADMIN',
          labelBn: 'অ্যাডমিন',
          pin: '1111',
          permissions: ['*']);

  bool get isTherapist => role == 'therapist';
  bool get isReceptionist => role == 'receptionist';
  bool get isAdmin => role == 'admin';

  bool can(String permission) {
    if (role == 'admin') return true;
    final def = config.roles[role];
    if (def == null) return false;
    return def.permissions.contains('*') ||
        def.permissions.contains(permission);
  }

  List<DashboardItem> get visibleItems => config.dashboardItems
      .where((i) => i.roles.contains(role))
      .toList(growable: false);

  void setRole(String next) {
    if (next == role) return;
    role = next;
    version++;
    notifyListeners();
  }

  void refresh() {
    version++;
    notifyListeners();
  }

  void navigateToModule(String moduleId) => moduleNavigator?.call(moduleId);

  Map<String, dynamic>? protocolById(String? id) {
    if (id == null) return null;
    for (final p in protocols) {
      if (p['id'] == id) return p;
    }
    return null;
  }
}

class AppScope extends InheritedNotifier<AppController> {
  const AppScope({
    super.key,
    required AppController controller,
    required super.child,
  }) : super(notifier: controller);

  static AppController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope missing above this widget');
    return scope!.notifier!;
  }
}

class AppEngine extends StatefulWidget {
  final AppConfig config;
  final CoreDb db;
  final List<Map<String, dynamic>> protocols;

  const AppEngine({
    super.key,
    required this.config,
    required this.db,
    required this.protocols,
  });

  @override
  State<AppEngine> createState() => _AppEngineState();
}

class _AppEngineState extends State<AppEngine> {
  late final AppController _controller;
  late PageController _pageController;
  int _page = 0;
  String _lastRole = 'admin';
  Timer? _backupTimer;

  @override
  void initState() {
    super.initState();
    _controller = AppController(
      config: widget.config,
      db: widget.db,
      protocols: widget.protocols,
    );
    _pageController = PageController();
    _controller.moduleNavigator = _goToModule;
    _controller.addListener(_onControllerChanged);
    _backupTimer =
        Timer.periodic(const Duration(minutes: 30), (_) => widget.db.autoBackup());
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.db.autoBackup());
  }

  void _onControllerChanged() {
    if (_controller.role != _lastRole) {
      _lastRole = _controller.role;
      _page = 0;
      _pageController.dispose();
      _pageController = PageController();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _backupTimer?.cancel();
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    _pageController.dispose();
    super.dispose();
  }

  List<_Module> _modulesFor(String role) {
    final modules = <_Module>[
      _Module('dashboard', 'Dashboard', Icons.space_dashboard_outlined,
          const DashboardPage()),
      _Module('registration', 'Registration', Icons.person_add_alt_1,
          const RegistrationPage()),
      _Module('patients', 'Patients', Icons.groups_rounded,
          const PatientsPage()),
      _Module('queue', 'Live Queue', Icons.groups_2_outlined, const QueuePage()),
      _Module('treatment', 'Treatments', Icons.medical_services_outlined,
          const TreatmentPage()),
      _Module('accounts', 'Accounts & Cash',
          Icons.account_balance_wallet_outlined, const AccountsPage()),
      _Module('protocols', 'Protocols', Icons.menu_book_rounded,
          const ProtocolLibraryPage()),
      _Module('research', 'Research Lab', Icons.science_outlined,
          const ResearchLabPage()),
      _Module('backup', 'Backup & Sync', Icons.cloud_sync_outlined,
          const BackupPage()),
      _Module('staff', 'Staff & Roles', Icons.badge_outlined, const StaffPage()),
    ];
    if (role == 'admin') return modules;
    if (role == 'receptionist') {
      return modules
          .where((m) => const [
                'dashboard',
                'registration',
                'patients',
                'queue',
                'accounts',
                'protocols'
              ].contains(m.id))
          .toList();
    }
    return modules
        .where((m) =>
            const ['dashboard', 'queue', 'treatment', 'protocols', 'research']
                .contains(m.id))
        .toList();
  }

  void _goToModule(String moduleId) {
    final modules = _modulesFor(_controller.role);
    final index = modules.indexWhere((m) => m.id == moduleId);
    if (index < 0) return;
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 340),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.config.palette;
    final modules = _modulesFor(_controller.role);
    if (_page >= modules.length) _page = modules.length - 1;
    return AppScope(
      controller: _controller,
      child: Scaffold(
        backgroundColor: palette.canvasDark,
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [palette.canvasDark, palette.canvasTeal, palette.canvasDark],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                _HudHeader(
                  controller: _controller,
                  onOpenModule: _goToModule,
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: modules.length,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemBuilder: (context, i) {
                      return _ModuleHost(
                        title: modules[i].title,
                        child: modules[i].builder,
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                  child: PillDots(
                    count: modules.length,
                    index: _page,
                    active: palette.gold,
                    inactive: palette.hudTeal,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Module {
  final String id;
  final String title;
  final IconData icon;
  final Widget builder;
  const _Module(this.id, this.title, this.icon, this.builder);
}

class _ModuleHost extends StatelessWidget {
  final String title;
  final Widget child;
  const _ModuleHost({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 10),
            child: Row(
              children: [
                Container(width: 3, height: 16, color: p.gold),
                const SizedBox(width: 8),
                Text(
                  title.toUpperCase(),
                  style: TextStyle(
                    color: p.gold,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                  ),
                ),
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _HudHeader extends StatelessWidget {
  final AppController controller;
  final void Function(String moduleId) onOpenModule;

  const _HudHeader({required this.controller, required this.onOpenModule});

  Future<void> _switchRole(BuildContext context, String role) async {
    final def = controller.config.roles[role];
    if (def == null) return;
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: controller.config.palette.papyrus,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: controller.config.palette.gold),
        ),
        title: Text('PIN - ${def.label}',
            style: TextStyle(color: controller.config.palette.ink)),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          keyboardType: TextInputType.number,
          autofocus: true,
          style: TextStyle(color: controller.config.palette.ink),
          decoration: const InputDecoration(labelText: 'Enter PIN'),
          onSubmitted: (v) => Navigator.pop(ctx, v == def.pin),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text == def.pin),
            child: const Text('Unlock'),
          ),
        ],
      ),
    );
    if (ok == true) {
      controller.setRole(role);
    } else if (ok == false && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Incorrect PIN')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = controller.config.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: HudFrame(
        color: p.hudTeal,
        glow: true,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 620;
            final titleWidget = Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: p.gold, width: 1.4),
                    color: p.gold.withValues(alpha: 0.12),
                  ),
                  child: Icon(Icons.healing_rounded, size: 16, color: p.gold),
                ),
                const SizedBox(width: 9),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        controller.config.appName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.papyrus,
                          fontSize: compact ? 12.5 : 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                      Text(
                        controller.config.appNameBn,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.hudCyan,
                          fontSize: compact ? 9.5 : 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );

            final roleMenu = _RoleSwitcher(
              controller: controller,
              onSelect: (r) => _switchRole(context, r),
            );

            return Row(
              children: [
                Expanded(child: titleWidget),
                const SizedBox(width: 8),
                if (!controller.isTherapist)
                  _AlertBell(controller: controller, onTap: onOpenModule),
                const SizedBox(width: 8),
                roleMenu,
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AlertBell extends StatelessWidget {
  final AppController controller;
  final void Function(String moduleId) onTap;

  const _AlertBell({required this.controller, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = controller.config.palette;
    return FutureBuilder<int>(
      future: controller.db.unsettledChargeCount(todayOnly: true),
      builder: (context, snap) {
        final count = snap.data ?? 0;
        return InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => onTap('accounts'),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(Icons.notifications_active_outlined,
                  color: count > 0 ? p.alertRed : p.hudTeal, size: 22),
              if (count > 0)
                Positioned(
                  right: -6,
                  top: -6,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: p.alertRed,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                            color: p.alertRed.withValues(alpha: 0.6),
                            blurRadius: 8)
                      ],
                    ),
                    child: Text(
                      '$count',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _RoleSwitcher extends StatelessWidget {
  final AppController controller;
  final ValueChanged<String> onSelect;

  const _RoleSwitcher({required this.controller, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final p = controller.config.palette;
    return PopupMenuButton<String>(
      onSelected: onSelect,
      color: p.papyrus,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: p.gold),
      ),
      itemBuilder: (context) => controller.config.roles.values
          .map((r) => PopupMenuItem<String>(
                value: r.key,
                child: Row(
                  children: [
                    Icon(
                      r.key == controller.role
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      size: 16,
                      color: r.key == controller.role ? p.hudTeal : p.inkSoft,
                    ),
                    const SizedBox(width: 8),
                    Text('${r.label}  •  ${r.labelBn}',
                        style: TextStyle(color: p.ink, fontSize: 12.5)),
                  ],
                ),
              ))
          .toList(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: p.gold.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: p.gold.withValues(alpha: 0.7)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shield_outlined, size: 14, color: p.gold),
            const SizedBox(width: 5),
            Text(
              controller.roleDef.label,
              style: TextStyle(
                color: p.gold,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
            Icon(Icons.arrow_drop_down, size: 16, color: p.gold),
          ],
        ),
      ),
    );
  }
}

// ============================================================== DASHBOARD PAGE
class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late Future<Map<String, num>> _summary;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _summary = AppScope.of(context).db.accountsSummary();
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final p = controller.config.palette;
    final items = controller.visibleItems;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FutureBuilder<Map<String, num>>(
          future: _summary,
          builder: (context, snap) {
            final s = snap.data ??
                const {'collected': 0, 'outstanding': 0, 'sessions': 0, 'patients': 0, 'waiting': 0, 'charged': 0};
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!controller.isTherapist) ...[
                  Row(
                    children: [
                      Expanded(
                        child: MetricCard(
                          label: 'Today Collected',
                          value: controller.config.money(s['collected'] ?? 0),
                          sub: 'Cash received today',
                          icon: Icons.payments_outlined,
                          accent: p.okGreen,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: MetricCard(
                          label: 'Outstanding',
                          value: controller.config.money(s['outstanding'] ?? 0),
                          sub: 'Unsettled + due',
                          icon: Icons.error_outline,
                          accent: (s['outstanding'] ?? 0) > 0
                              ? p.alertRed
                              : p.okGreen,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: [
                    Expanded(
                      child: MetricCard(
                        label: 'Patients',
                        value: '${s['patients'] ?? 0}',
                        sub: 'Total registered',
                        icon: Icons.groups_rounded,
                        accent: p.hudTeal,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: MetricCard(
                        label: 'Sessions Today',
                        value: '${s['sessions'] ?? 0}',
                        sub: controller.isTherapist
                            ? 'Completed today'
                            : 'Auto-billed',
                        icon: Icons.medical_services_outlined,
                        accent: p.hudCyan,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: MetricCard(
                        label: 'In Queue',
                        value: '${s['waiting'] ?? 0}',
                        sub: 'Waiting now',
                        icon: Icons.groups_2_outlined,
                        accent: p.gold,
                      ),
                    ),
                  ],
                ),
                if (!controller.isTherapist && (s['outstanding'] ?? 0) > 0) ...[
                  const SizedBox(height: 12),
                  _UnpaidAlertBanner(controller: controller),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        SectionLabel(
          controller.isTherapist ? 'Treatment Console' : 'Quick Modules',
          trailing: '${items.length} ACTIVE',
        ),
        const SizedBox(height: 10),
        _DynamicGrid(items: items),
      ],
    );
  }
}

class _UnpaidAlertBanner extends StatelessWidget {
  final AppController controller;
  const _UnpaidAlertBanner({required this.controller});

  @override
  Widget build(BuildContext context) {
    final p = controller.config.palette;
    return HudFrame(
      color: p.alertRed,
      glow: true,
      fill: LinearGradient(colors: [
        p.alertRed.withValues(alpha: 0.16),
        p.canvasTeal.withValues(alpha: 0.35),
      ]),
      child: Row(
        children: [
          Icon(Icons.notifications_active, color: p.alertRed, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Unsettled session bills pending. Settle before Lock Daily Cash.',
              style: TextStyle(color: p.papyrus, fontSize: 11.5),
            ),
          ),
          const SizedBox(width: 8),
          AlertBadge(
            text: 'ACTION',
            color: p.alertRed,
            icon: Icons.priority_high_rounded,
          ),
        ],
      ),
    );
  }
}

class _DynamicGrid extends StatelessWidget {
  final List<DashboardItem> items;
  const _DynamicGrid({required this.items});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const PapyrusCard(
        child: EmptyState(
          message: 'No modules available for this role.',
          icon: Icons.lock_outline,
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        int cols;
        if (items.length <= 2) {
          cols = items.length;
        } else if (items.length <= 4) {
          cols = 2;
        } else if (w >= 1100) {
          cols = 4;
        } else {
          cols = 3;
        }
        final gap = 10.0;
        final tileWidth = (w - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: items
              .map((item) => SizedBox(
                    width: tileWidth,
                    child: _DashboardTile(item: item),
                  ))
              .toList(),
        );
      },
    );
  }
}

class _DashboardTile extends StatelessWidget {
  final DashboardItem item;
  const _DashboardTile({required this.item});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final p = controller.config.palette;
    return AspectRatio(
      aspectRatio: 1.06,
      child: PapyrusCard(
        padding: const EdgeInsets.all(11),
        onTap: () => controller.navigateToModule(item.module),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                gradient: LinearGradient(colors: [
                  p.hudTeal.withValues(alpha: 0.2),
                  p.gold.withValues(alpha: 0.12),
                ]),
                border: Border.all(color: p.hudTeal.withValues(alpha: 0.4)),
              ),
              child: Icon(iconFor(item.icon), size: 18, color: p.hudTeal),
            ),
            const Spacer(),
            Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.ink,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              item.titleBn,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.inkSoft, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================ REGISTRATION PAGE
class RegistrationPage extends StatefulWidget {
  const RegistrationPage({super.key});

  @override
  State<RegistrationPage> createState() => _RegistrationPageState();
}

class _RegistrationPageState extends State<RegistrationPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _age = TextEditingController();
  final _address = TextEditingController();
  final _diagnosis = TextEditingController();
  final _fee = TextEditingController();
  String _gender = 'Male';
  String? _protocolId;
  List<Map<String, Object?>> _custom = const [];
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    if (_fee.text.isEmpty) {
      _fee.text = app.config.defaultFee.toStringAsFixed(0);
    }
    app.db.customProtocols().then((v) {
      if (mounted) setState(() => _custom = v);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _age.dispose();
    _address.dispose();
    _diagnosis.dispose();
    _fee.dispose();
    super.dispose();
  }

  List<Map<String, String>> _protocolOptions(AppController app) {
    final list = <Map<String, String>>[];
    for (final p in app.protocols) {
      list.add({
        'id': textOr(p['id']),
        'title': textOr(p['title_en']),
      });
    }
    for (final p in _custom) {
      list.add({
        'id': 'custom_${p['id']}',
        'title': textOr(p['title_en']),
      });
    }
    return list;
  }

  void _onProtocolChanged(AppController app, String? id, StateSetter setLocal) {
    setLocal(() => _protocolId = id);
    final proto = app.protocolById(id);
    if (proto != null) {
      if (_diagnosis.text.trim().isEmpty) {
        _diagnosis.text = textOr(proto['diagnosis']);
      }
      final fee = numOr(proto['default_fee'], app.config.defaultFee);
      _fee.text = fee.toStringAsFixed(0);
    }
  }

  Future<void> _submit(AppController app) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final id = await app.db.nextPatientCode();
      final now = DateTime.now();
      final fee = numOr(double.tryParse(_fee.text.trim()), app.config.defaultFee);
      await app.db.createPatient({
        'id': id,
        'name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'age': int.tryParse(_age.text.trim()) ?? 0,
        'gender': _gender,
        'address': _address.text.trim(),
        'diagnosis': _diagnosis.text.trim(),
        'protocol_id': _protocolId,
        'regular_fee': fee,
        'notes': '',
        'created_at': now.toIso8601String(),
      });
      _name.clear();
      _phone.clear();
      _age.clear();
      _address.clear();
      _diagnosis.clear();
      _protocolId = null;
      _fee.text = app.config.defaultFee.toStringAsFixed(0);
      app.refresh();
      if (!mounted) return;
      await _showConfirmation(app, id);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _showConfirmation(AppController app, String patientId) async {
    final p = app.config.palette;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: HudFrame(
            color: p.gold,
            glow: true,
            radius: 18,
            padding: const EdgeInsets.all(4),
            fill: LinearGradient(colors: [p.papyrus, p.papyrusAlt]),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.okGreen.withValues(alpha: 0.16),
                      border: Border.all(color: p.okGreen, width: 1.6),
                      boxShadow: [
                        BoxShadow(
                            color: p.okGreen.withValues(alpha: 0.4),
                            blurRadius: 16)
                      ],
                    ),
                    child: Icon(Icons.check_rounded, color: p.okGreen, size: 30),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Patient Account Created Successfully!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    patientId,
                    style: TextStyle(
                      color: p.hudTeal,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 18),
                  HudButton(
                    label: 'Open Patient Account',
                    icon: Icons.arrow_forward_rounded,
                    style: HudButtonStyle.primary,
                    expand: true,
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _openProfile(patientId);
                    },
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: Text('Register another',
                        style: TextStyle(color: p.inkSoft, fontSize: 12)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openProfile(String patientId) {
    final app = AppScope.of(context);
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PatientProfilePage(
        controller: app,
        patientId: patientId,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = app.config.palette;
    return Form(
      key: _formKey,
      child: PapyrusCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionLabel('Patient Registration',
                trailing: app.config.money(app.config.defaultFee)),
            const SizedBox(height: 12),
            HudTextField(
              controller: _name,
              label: 'Full Name *',
              hint: 'রোগীর নাম',
              prefixIcon: Icons.person_outline,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Name is required' : null,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: HudTextField(
                    controller: _phone,
                    label: 'Phone',
                    hint: '01XXXXXXXXX',
                    keyboardType: TextInputType.phone,
                    prefixIcon: Icons.phone_outlined,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: HudTextField(
                    controller: _age,
                    label: 'Age',
                    hint: 'Years',
                    keyboardType: TextInputType.number,
                    prefixIcon: Icons.cake_outlined,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _GenderDropdown(
                    value: _gender,
                    onChanged: (v) => setState(() => _gender = v),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ProtocolDropdown(
                    value: _protocolId,
                    options: _protocolOptions(app),
                    onChanged: (v) => _onProtocolChanged(app, v, setState),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            HudTextField(
              controller: _diagnosis,
              label: 'Diagnosis',
              hint: 'রোগ নির্ণয়',
              prefixIcon: Icons.assignment_outlined,
            ),
            const SizedBox(height: 10),
            HudTextField(
              controller: _address,
              label: 'Address',
              hint: 'ঠিকানা',
              maxLines: 2,
              prefixIcon: Icons.home_outlined,
            ),
            const SizedBox(height: 10),
            HudTextField(
              controller: _fee,
              label: 'Regular Session Fee',
              hint: '250',
              keyboardType: TextInputType.number,
              prefixIcon: Icons.payments_outlined,
            ),
            const SizedBox(height: 16),
            HudButton(
              label: _saving ? 'Saving...' : 'Create Patient Account',
              icon: Icons.person_add_alt_1,
              style: HudButtonStyle.gold,
              expand: true,
              onPressed: _saving ? null : () => _submit(app),
            ),
            const SizedBox(height: 6),
            Center(
              child: Text(
                'A unique AL-P-XXX account code is generated automatically.',
                style: TextStyle(color: p.inkSoft, fontSize: 10.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GenderDropdown extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _GenderDropdown({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      dropdownColor: p.papyrus,
      style: TextStyle(color: p.ink, fontSize: 13.5),
      decoration: const InputDecoration(labelText: 'Gender'),
      items: const ['Male', 'Female', 'Other']
          .map((g) => DropdownMenuItem(
                value: g,
                child: Text(g, style: TextStyle(color: p.ink)),
              ))
          .toList(),
      onChanged: (v) => onChanged(v ?? value),
    );
  }
}

class _ProtocolDropdown extends StatelessWidget {
  final String? value;
  final List<Map<String, String>> options;
  final ValueChanged<String?> onChanged;
  const _ProtocolDropdown({
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      dropdownColor: p.papyrus,
      style: TextStyle(color: p.ink, fontSize: 13.5),
      decoration: const InputDecoration(labelText: 'Protocol'),
      hint: Text('Select', style: TextStyle(color: p.inkSoft, fontSize: 13)),
      items: options
          .map((o) => DropdownMenuItem(
                value: o['id'],
                child: Text(
                  o['title'] ?? '',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.ink, fontSize: 13),
                ),
              ))
          .toList(),
      onChanged: onChanged,
    );
  }
}

// =============================================================== PATIENTS PAGE
class PatientsPage extends StatefulWidget {
  const PatientsPage({super.key});

  @override
  State<PatientsPage> createState() => _PatientsPageState();
}

class _PatientsPageState extends State<PatientsPage> {
  final _search = TextEditingController();
  Future<List<Map<String, Object?>>>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).db.patients();
  }

  void _reload(AppController app) {
    setState(() {
      _future = app.db.patients(search: _search.text);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = app.config.palette;
    return Column(
      children: [
        HudFrame(
          color: p.hudTeal,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          child: Row(
            children: [
              Icon(Icons.search, color: p.hudTeal, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (_) => _reload(app),
                  style: TextStyle(color: p.papyrus, fontSize: 13),
                  cursorColor: p.gold,
                  decoration: InputDecoration(
                    hintText: 'Search name, phone, diagnosis or ID',
                    hintStyle: TextStyle(
                        color: p.papyrus.withValues(alpha: 0.55), fontSize: 12.5),
                    border: InputBorder.none,
                    filled: false,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              IconButton(
                icon: Icon(Icons.refresh, color: p.gold, size: 18),
                onPressed: () => _reload(app),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FutureBuilder<List<Map<String, Object?>>>(
          future: _future,
          builder: (context, snap) {
            if (!snap.hasData) {
              return const Padding(
                padding: EdgeInsets.all(30),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final rows = snap.data!;
            if (rows.isEmpty) {
              return const PapyrusCard(
                child: EmptyState(
                  message: 'No patient accounts yet.\nRegister a patient to begin.',
                  icon: Icons.groups_outlined,
                ),
              );
            }
            return Column(
              children: rows
                  .map((row) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _PatientTile(controller: app, row: row),
                      ))
                  .toList(),
            );
          },
        ),
      ],
    );
  }
}

class _PatientTile extends StatelessWidget {
  final AppController controller;
  final Map<String, Object?> row;
  const _PatientTile({required this.controller, required this.row});

  @override
  Widget build(BuildContext context) {
    final p = controller.config.palette;
    final created =
        DateTime.tryParse(textOr(row['created_at'])) ?? DateTime.now();
    return PapyrusCard(
      padding: const EdgeInsets.all(12),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PatientProfilePage(
          controller: controller,
          patientId: textOr(row['id']),
        ),
      )),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: p.hudTeal.withValues(alpha: 0.14),
              border: Border.all(color: p.hudTeal.withValues(alpha: 0.45)),
            ),
            child: Center(
              child: Text(
                textOr(row['name']).isEmpty ? '?' : textOr(row['name'])[0].toUpperCase(),
                style: TextStyle(
                    color: p.hudTeal, fontWeight: FontWeight.w800, fontSize: 18),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  textOr(row['name']),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: p.ink, fontSize: 14, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  '${textOr(row['id'])}  •  ${textOr(row['diagnosis'], 'No diagnosis')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.inkSoft, fontSize: 11),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.phone_outlined, size: 11, color: p.inkSoft),
                    const SizedBox(width: 3),
                    Text(textOr(row['phone'], '—'),
                        style: TextStyle(color: p.inkSoft, fontSize: 10.5)),
                    const SizedBox(width: 10),
                    Icon(Icons.event_outlined, size: 11, color: p.inkSoft),
                    const SizedBox(width: 3),
                    Text(AppTheme.fmtDate(created),
                        style: TextStyle(color: p.inkSoft, fontSize: 10.5)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.chevron_right, color: p.gold),
        ],
      ),
    );
  }
}

// ======================================================= PATIENT PROFILE PAGE
class PatientProfilePage extends StatefulWidget {
  final AppController controller;
  final String patientId;

  const PatientProfilePage({
    super.key,
    required this.controller,
    required this.patientId,
  });

  @override
  State<PatientProfilePage> createState() => _PatientProfilePageState();
}

class _PatientProfilePageState extends State<PatientProfilePage> {
  late Future<Map<String, Object?>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Map<String, Object?>> _load() async {
    final db = widget.controller.db;
    final patient = await db.patient(widget.patientId);
    final sessions = await db.sessionsForPatient(widget.patientId);
    final ledger = await db.ledgerForPatient(widget.patientId);
    final todayQueue = await db.queueToday();
    Map<String, Object?>? queue;
    for (final q in todayQueue) {
      if (q['patient_id'] == widget.patientId && q['status'] != 'done') {
        queue = q;
        break;
      }
    }
    return {
      'patient': patient,
      'sessions': sessions,
      'ledger': ledger,
      'queue': queue,
    };
  }

  void _reload() {
    widget.controller.refresh();
    setState(() => _future = _load());
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.controller;
    final p = app.config.palette;
    final canBilling = !app.isTherapist;
    final tabs = <Tab>[
      const Tab(text: 'Info'),
      const Tab(text: 'Queue'),
      const Tab(text: 'Treatment & Outcome'),
      if (canBilling) const Tab(text: 'Billing'),
    ];
    return Scaffold(
      backgroundColor: p.canvasDark,
      appBar: AppBar(
        backgroundColor: p.canvasTeal,
        elevation: 0,
        iconTheme: IconThemeData(color: p.gold),
        title: FutureBuilder<Map<String, Object?>>(
          future: _future,
          builder: (context, snap) {
            final patient = (snap.data?['patient'] as Map?)?.cast<String, Object?>();
            return Text(
              patient == null ? widget.patientId : textOr(patient['name']),
              style: TextStyle(
                color: p.papyrus,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            );
          },
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(2),
          child: Container(height: 2, color: p.gold.withValues(alpha: 0.7)),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Center(
              child: AlertBadge(
                text: widget.patientId,
                color: p.hudTeal,
                icon: Icons.badge_outlined,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<Map<String, Object?>>(
          future: _future,
          builder: (context, snap) {
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final data = snap.data!;
            final patient =
                (data['patient'] as Map?)?.cast<String, Object?>();
            if (patient == null) {
              return const EmptyState(message: 'Patient not found.');
            }
            final sessions =
                (data['sessions'] as List?)?.cast<Map<String, Object?>>() ??
                    const [];
            final ledger =
                (data['ledger'] as List?)?.cast<Map<String, Object?>>() ??
                    const [];
            final queue =
                (data['queue'] as Map?)?.cast<String, Object?>();
            return DefaultTabController(
              length: tabs.length,
              child: Column(
                children: [
                  Container(
                    color: p.canvasTeal.withValues(alpha: 0.6),
                    child: TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      indicatorColor: p.gold,
                      indicatorWeight: 2.5,
                      labelColor: p.gold,
                      unselectedLabelColor: p.hudCyan,
                      labelStyle: const TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.w700),
                      tabs: tabs,
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _InfoTab(
                          controller: app,
                          patient: patient,
                          sessions: sessions,
                          showMoney: canBilling,
                        ),
                        _QueueTab(
                          controller: app,
                          patient: patient,
                          queue: queue,
                          sessions: sessions,
                          onChanged: _reload,
                        ),
                        _TreatmentTab(
                          controller: app,
                          patient: patient,
                          sessions: sessions,
                          onChanged: _reload,
                        ),
                        if (canBilling)
                          _BillingTab(
                            controller: app,
                            patient: patient,
                            ledger: ledger,
                            onChanged: _reload,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _InfoTab extends StatelessWidget {
  final AppController controller;
  final Map<String, Object?> patient;
  final List<Map<String, Object?>> sessions;
  final bool showMoney;

  const _InfoTab({
    required this.controller,
    required this.patient,
    required this.sessions,
    required this.showMoney,
  });

  @override
  Widget build(BuildContext context) {
    final p = controller.config.palette;
    final created =
        DateTime.tryParse(textOr(patient['created_at'])) ?? DateTime.now();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PapyrusCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: p.hudTeal.withValues(alpha: 0.14),
                        border:
                            Border.all(color: p.hudTeal.withValues(alpha: 0.5)),
                      ),
                      child: Center(
                        child: Text(
                          textOr(patient['name']).isEmpty
                              ? '?'
                              : textOr(patient['name'])[0].toUpperCase(),
                          style: TextStyle(
                              color: p.hudTeal,
                              fontSize: 20,
                              fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            textOr(patient['name']),
                            style: TextStyle(
                                color: p.ink,
                                fontSize: 16,
                                fontWeight: FontWeight.w800),
                          ),
                          Text(
                            textOr(patient['id']),
                            style: TextStyle(
                                color: p.hudTeal,
                                fontSize: 11.5,
                                letterSpacing: 1.4,
                                fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                    StatusChip(
                      label: '${sessions.length} sessions',
                      color: p.okGreen,
                      icon: Icons.medical_services_outlined,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _DetailRow(label: 'Diagnosis', value: textOr(patient['diagnosis'], '—')),
                _DetailRow(
                    label: 'Age / Gender',
                    value:
                        '${textOr(patient['age'], '—')} yrs  •  ${textOr(patient['gender'], '—')}'),
                _DetailRow(label: 'Phone', value: textOr(patient['phone'], '—')),
                _DetailRow(label: 'Address', value: textOr(patient['address'], '—')),
                _DetailRow(
                    label: 'Protocol',
                    value: textOr(controller.protocolById(textOr(patient['protocol_id']))?['title_en'], '—')),
                _DetailRow(label: 'Registered', value: AppTheme.fmtDate(created)),
                if (showMoney)
                  _DetailRow(
                      label: 'Regular Fee',
                      value:
                          controller.config.money(numOr(patient['regular_fee']))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(label,
                style: TextStyle(
                    color: p.inkSoft,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4)),
          ),
          Expanded(
            child: Text(value,
                style: TextStyle(
                    color: p.ink, fontSize: 12.5, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

class _QueueTab extends StatelessWidget {
  final AppController controller;
  final Map<String, Object?> patient;
  final Map<String, Object?>? queue;
  final List<Map<String, Object?>> sessions;
  final VoidCallback onChanged;

  const _QueueTab({
    required this.controller,
    required this.patient,
    required this.queue,
    required this.sessions,
    required this.onChanged,
  });

  Future<void> _add() async {
    await controller.db.enqueue(textOr(patient['id']));
    controller.refresh();
    onChanged();
  }

  Future<void> _setStatus(int id, String status) async {
    await controller.db.setQueueStatus(id, status);
    controller.refresh();
    onChanged();
  }

  Future<void> _remove(int id) async {
    await controller.db.removeFromQueue(id);
    controller.refresh();
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final p = controller.config.palette;
    final status = queue == null ? 'not_queued' : textOr(queue!['status']);
    final statusColor = switch (status) {
      'waiting' => p.gold,
      'in_session' => p.hudCyan,
      'done' => p.okGreen,
      _ => p.inkSoft,
    };
    final canManage = controller.can('queue.manage') || controller.can('queue.view');
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PapyrusCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionLabel('Live Queue Status', trailing: status.toUpperCase()),
                const SizedBox(height: 12),
                Row(
                  children: [
                    StatusChip(
                      label: status == 'not_queued'
                          ? 'Not in queue'
                          : status.replaceAll('_', ' ').toUpperCase(),
                      color: statusColor,
                      icon: Icons.groups_2_outlined,
                    ),
                    const Spacer(),
                    if (status == 'not_queued')
                      HudButton(
                        label: 'Add to Queue',
                        icon: Icons.add,
                        onPressed: canManage ? _add : null,
                      )
                    else
                      Wrap(
                        spacing: 8,
                        children: [
                          if (status == 'waiting')
                            HudButton(
                              label: 'Start',
                              icon: Icons.play_arrow_rounded,
                              onPressed: canManage
                                  ? () => _setStatus(numOr(queue!['id']).toInt(), 'in_session')
                                  : null,
                            ),
                          if (status == 'in_session')
                            HudButton(
                              label: 'Mark Done',
                              icon: Icons.check_rounded,
                              style: HudButtonStyle.gold,
                              onPressed: canManage
                                  ? () => _setStatus(numOr(queue!['id']).toInt(), 'done')
                                  : null,
                            ),
                          HudButton(
                            label: 'Remove',
                            icon: Icons.close,
                            style: HudButtonStyle.danger,
                            onPressed: canManage
                                ? () => _remove(numOr(queue!['id']).toInt())
                                : null,
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          PapyrusCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionLabel('Visit History',
                    trailing: '${sessions.length} SESSIONS'),
                const SizedBox(height: 8),
                if (sessions.isEmpty)
                  Text('No completed sessions recorded yet.',
                      style: TextStyle(color: p.inkSoft, fontSize: 12))
                else
                  ...sessions.take(6).map((s) => _DetailRow(
                        label: 'Session ${textOr(s['session_no'])}',
                        value: AppTheme.fmtDate(
                            DateTime.tryParse(textOr(s['completed_at'])) ??
                                DateTime.now()),
                      )),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TreatmentTab extends StatelessWidget {
  final AppController controller;
  final Map<String, Object?> patient;
  final List<Map<String, Object?>> sessions;
  final VoidCallback onChanged;

  const _TreatmentTab({
    required this.controller,
    required this.patient,
    required this.sessions,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = controller.config.palette;
    final canTreat = controller.can('treatment.complete');
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (canTreat) ...[
            _SessionForm(
              controller: controller,
              patient: patient,
              onCompleted: onChanged,
            ),
            const SizedBox(height: 14),
          ],
          PapyrusCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionLabel('Session Outcome Log',
                    trailing: '${sessions.length} RECORDS'),
                if (sessions.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text('No sessions yet.',
                        style: TextStyle(color: p.inkSoft, fontSize: 12)),
                  )
                else
                  ...sessions.map((s) => _SessionRow(session: s)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  final Map<String, Object?> session;
  const _SessionRow({required this.session});

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    final date = DateTime.tryParse(textOr(session['completed_at'])) ??
        DateTime.now();
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.gold.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Session ${textOr(session['session_no'])}',
                style: TextStyle(
                    color: p.ink, fontWeight: FontWeight.w800, fontSize: 12.5),
              ),
              const Spacer(),
              Text(AppTheme.fmtDateTime(date),
                  style: TextStyle(color: p.inkSoft, fontSize: 10)),
            ],
          ),
          const SizedBox(height: 5),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              StatusChip(
                label: 'Pain ${numOr(session['pain_before']).toInt()}→${numOr(session['pain_after']).toInt()}',
                color: p.alertRed,
                icon: Icons.trending_down,
              ),
              StatusChip(
                label: 'Recovery ${numOr(session['recovery_pct']).toStringAsFixed(0)}%',
                color: p.okGreen,
                icon: Icons.trending_up,
              ),
              StatusChip(
                label: 'ROM ${numOr(session['rom']).toStringAsFixed(0)}°',
                color: p.hudCyan,
                icon: Icons.sync_alt,
              ),
              StatusChip(
                label: textOr(session['modality'], '—'),
                color: p.gold,
                icon: Icons.bolt,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SessionForm extends StatefulWidget {
  final AppController controller;
  final Map<String, Object?> patient;
  final VoidCallback onCompleted;

  const _SessionForm({
    required this.controller,
    required this.patient,
    required this.onCompleted,
  });

  @override
  State<_SessionForm> createState() => _SessionFormState();
}

class _SessionFormState extends State<_SessionForm> {
  double _painBefore = 6;
  double _painAfter = 3;
  double _rom = 90;
  double _recovery = 40;
  String _modality = kModalities.first;
  final _therapist = TextEditingController();
  final _notes = TextEditingController();
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_therapist.text.isEmpty) {
      _therapist.text = widget.controller.roleDef.label;
    }
  }

  @override
  void dispose() {
    _therapist.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _complete() async {
    setState(() => _saving = true);
    final app = widget.controller;
    final fee = numOr(widget.patient['regular_fee'], app.config.defaultFee);
    try {
      await app.db.completeSession(
        patientId: textOr(widget.patient['id']),
        painBefore: _painBefore,
        painAfter: _painAfter,
        rom: _rom,
        recoveryPct: _recovery,
        modality: _modality,
        protocolId: textOr(widget.patient['protocol_id']),
        therapist: _therapist.text.trim().isEmpty
            ? app.roleDef.label
            : _therapist.text.trim(),
        notes: _notes.text.trim(),
      );
      app.refresh();
      if (!mounted) return;
      final p = app.config.palette;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: p.papyrus,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: p.okGreen),
          ),
          title: Row(
            children: [
              Icon(Icons.check_circle, color: p.okGreen),
              const SizedBox(width: 8),
              Text('Session Complete',
                  style: TextStyle(color: p.ink, fontSize: 15)),
            ],
          ),
          content: Text(
            'Session recorded. ${app.config.money(fee)} auto-queued as an unsettled bill.\n\n'
            'বিল বাকি: ${app.config.money(fee)}',
            style: TextStyle(color: p.inkSoft, fontSize: 13),
          ),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: p.hudTeal),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      widget.onCompleted();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.controller.config.palette;
    return PapyrusCard(
      glow: true,
      borderColor: p.hudTeal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionLabel('Record Session Outcome',
              trailing: widget.controller.roleDef.label),
          const SizedBox(height: 6),
          _slider('VAS Pain Before', _painBefore, 0, 10, 10,
              (v) => setState(() => _painBefore = v), p.alertRed),
          _slider('VAS Pain After', _painAfter, 0, 10, 10,
              (v) => setState(() => _painAfter = v), p.hudCyan),
          _slider('ROM (degrees)', _rom, 0, 150, 30,
              (v) => setState(() => _rom = v), p.gold),
          _slider('Recovery %', _recovery, 0, 100, 20,
              (v) => setState(() => _recovery = v), p.okGreen),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _modality,
            isExpanded: true,
            dropdownColor: p.papyrus,
            style: TextStyle(color: p.ink, fontSize: 13.5),
            decoration: const InputDecoration(labelText: 'Modality'),
            items: kModalities
                .map((m) => DropdownMenuItem(
                      value: m,
                      child: Text(m, style: TextStyle(color: p.ink)),
                    ))
                .toList(),
            onChanged: (v) => setState(() => _modality = v ?? _modality),
          ),
          const SizedBox(height: 10),
          HudTextField(
            controller: _therapist,
            label: 'Therapist',
            prefixIcon: Icons.badge_outlined,
          ),
          const SizedBox(height: 10),
          HudTextField(
            controller: _notes,
            label: 'Session Notes',
            maxLines: 2,
            prefixIcon: Icons.notes_outlined,
          ),
          const SizedBox(height: 14),
          HudButton(
            label: _saving ? 'Saving...' : 'SESSION COMPLETE',
            icon: Icons.check_circle_outline,
            style: HudButtonStyle.gold,
            expand: true,
            onPressed: _saving ? null : _complete,
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              'Auto-billing triggers a red alert for accounts.',
              style: TextStyle(color: p.inkSoft, fontSize: 10.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _slider(String label, double value, double min, double max, int divs,
      ValueChanged<double> onChanged, Color color) {
    final p = widget.controller.config.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label,
                  style: TextStyle(
                      color: p.inkSoft,
                      fontSize: 11,
                      fontWeight: FontWeight.w700)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: color.withValues(alpha: 0.5)),
              ),
              child: Text(
                value.toStringAsFixed(0),
                style: TextStyle(
                    color: color, fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: color,
            thumbColor: color,
            inactiveTrackColor: color.withValues(alpha: 0.2),
            trackHeight: 3,
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
          ),
          child: Slider(
            value: value,
            min: min,
            max: max,
            divisions: divs,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _BillingTab extends StatelessWidget {
  final AppController controller;
  final Map<String, Object?> patient;
  final List<Map<String, Object?>> ledger;
  final VoidCallback onChanged;

  const _BillingTab({
    required this.controller,
    required this.patient,
    required this.ledger,
    required this.onChanged,
  });

  Future<void> _collect(int id) async {
    await controller.db.collectPayment(id);
    controller.refresh();
    onChanged();
  }

  Future<void> _due(int id) async {
    await controller.db.markDue(id);
    controller.refresh();
    onChanged();
  }

  Future<void> _collectAll() async {
    await controller.db.collectPatientDues(textOr(patient['id']));
    controller.refresh();
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final p = controller.config.palette;
    final outstanding = ledger
        .where((e) =>
            e['type'] == 'charge' &&
            (e['status'] == 'unsettled' || e['status'] == 'due'))
        .fold<num>(0, (sum, e) => sum + numOr(e['amount']));
    final paid = ledger
        .where((e) => e['type'] == 'payment')
        .fold<num>(0, (sum, e) => sum + numOr(e['amount']));
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: MetricCard(
                  label: 'Outstanding',
                  value: controller.config.money(outstanding),
                  icon: Icons.error_outline,
                  accent: outstanding > 0 ? p.alertRed : p.okGreen,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: MetricCard(
                  label: 'Paid',
                  value: controller.config.money(paid),
                  icon: Icons.payments_outlined,
                  accent: p.okGreen,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (outstanding > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: HudButton(
                label: 'Collect All Dues',
                icon: Icons.payments,
                style: HudButtonStyle.gold,
                expand: true,
                onPressed: controller.can('billing.collect') ? _collectAll : null,
              ),
            ),
          PapyrusCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionLabel('Ledger & Session Log',
                    trailing: '${ledger.length} ENTRIES'),
                if (ledger.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text('No billing entries yet.',
                        style: TextStyle(color: p.inkSoft, fontSize: 12)),
                  )
                else
                  ...ledger.map((e) => _LedgerRow(
                        entry: e,
                        controller: controller,
                        onCollect: _collect,
                        onDue: _due,
                      )),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LedgerRow extends StatelessWidget {
  final Map<String, Object?> entry;
  final AppController controller;
  final void Function(int) onCollect;
  final void Function(int) onDue;

  const _LedgerRow({
    required this.entry,
    required this.controller,
    required this.onCollect,
    required this.onDue,
  });

  @override
  Widget build(BuildContext context) {
    final p = controller.config.palette;
    final type = textOr(entry['type']);
    final status = textOr(entry['status']);
    final id = numOr(entry['id']).toInt();
    final isCharge = type == 'charge';
    final actionNeeded = isCharge && (status == 'unsettled' || status == 'due');
    final color = switch (status) {
      'paid' || 'settled' => p.okGreen,
      'due' => p.gold,
      'unsettled' => p.alertRed,
      _ => p.inkSoft,
    };
    final date = DateTime.tryParse(textOr(entry['created_at'])) ?? DateTime.now();
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isCharge ? Icons.arrow_upward : Icons.arrow_downward,
                size: 14,
                color: color,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isCharge
                      ? 'Session Charge${entry['session_no'] == null ? '' : ' • #${entry['session_no']}'}'
                      : 'Payment Received',
                  style: TextStyle(
                      color: p.ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                controller.config.money(numOr(entry['amount'])),
                style: TextStyle(
                    color: p.ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              StatusChip(label: status.toUpperCase(), color: color),
              const SizedBox(width: 8),
              Text(AppTheme.fmtDateTime(date),
                  style: TextStyle(color: p.inkSoft, fontSize: 10)),
              const Spacer(),
              if (actionNeeded) ...[
                _miniButton('Collect', p.okGreen,
                    controller.can('billing.collect') ? () => onCollect(id) : null),
                const SizedBox(width: 6),
                _miniButton('Mark Due', p.gold,
                    controller.can('billing.due') ? () => onDue(id) : null),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniButton(String label, Color color, VoidCallback? onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: onTap == null ? 0.05 : 0.16),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Text(label,
            style: TextStyle(
                color: color,
                fontSize: 10,
                fontWeight: FontWeight.w700)),
      ),
    );
  }
}

// ================================================================== QUEUE PAGE
class QueuePage extends StatefulWidget {
  const QueuePage({super.key});

  @override
  State<QueuePage> createState() => _QueuePageState();
}

class _QueuePageState extends State<QueuePage> {
  Future<List<Map<String, Object?>>>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).db.queueToday();
  }

  void _reload(AppController app) {
    setState(() => _future = app.db.queueToday());
  }

  Future<void> _start(int id, AppController app) async {
    await app.db.setQueueStatus(id, 'in_session');
    app.refresh();
    _reload(app);
  }

  Future<void> _done(int id, AppController app) async {
    await app.db.setQueueStatus(id, 'done');
    app.refresh();
    _reload(app);
  }

  Future<void> _remove(int id, AppController app) async {
    await app.db.removeFromQueue(id);
    app.refresh();
    _reload(app);
  }

  Future<void> _openProfile(AppController app, String patientId) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) =>
          PatientProfilePage(controller: app, patientId: patientId),
    ));
    _reload(app);
  }

  Future<void> _addPatientDialog(AppController app) async {
    final patients = await app.db.patients();
    if (!mounted) return;
    if (patients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Register a patient first.')),
      );
      return;
    }
    String? selected;
    final p = app.config.palette;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.papyrus,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: p.gold),
        ),
        title: Text('Add Patient to Queue',
            style: TextStyle(color: p.ink, fontSize: 15)),
        content: SizedBox(
          width: 380,
          child: DropdownButtonFormField<String>(
            initialValue: selected,
            isExpanded: true,
            dropdownColor: p.papyrus,
            style: TextStyle(color: p.ink, fontSize: 13),
            decoration: const InputDecoration(labelText: 'Patient'),
            items: patients
                .map((pt) => DropdownMenuItem(
                      value: textOr(pt['id']),
                      child: Text(
                        '${textOr(pt['name'])} • ${textOr(pt['id'])}',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.ink, fontSize: 12.5),
                      ),
                    ))
                .toList(),
            onChanged: (v) => selected = v,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: p.hudTeal),
            onPressed: () async {
              if (selected == null) return;
              await app.db.enqueue(selected!);
              app.refresh();
              if (ctx.mounted) Navigator.pop(ctx);
              _reload(app);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = app.config.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: HudButton(
                label: 'Add Patient to Queue',
                icon: Icons.person_add_alt_1,
                style: HudButtonStyle.gold,
                onPressed: app.can('queue.manage')
                    ? () => _addPatientDialog(app)
                    : null,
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
        FutureBuilder<List<Map<String, Object?>>>(
          future: _future,
          builder: (context, snap) {
            if (!snap.hasData) {
              return const Padding(
                padding: EdgeInsets.all(30),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final rows = snap.data!;
            if (rows.isEmpty) {
              return const PapyrusCard(
                child: EmptyState(
                  message: 'Queue is clear for today.\nAdd a patient to begin.',
                  icon: Icons.groups_2_outlined,
                ),
              );
            }
            return Column(
              children: rows
                  .map((row) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _QueueRow(
                          row: row,
                          app: app,
                          onOpen: () => _openProfile(app, textOr(row['patient_id'])),
                          onStart: () => _start(numOr(row['id']).toInt(), app),
                          onDone: () => _done(numOr(row['id']).toInt(), app),
                          onRemove: () =>
                              _remove(numOr(row['id']).toInt(), app),
                        ),
                      ))
                  .toList(),
            );
          },
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(Icons.info_outline, size: 13, color: p.hudCyan),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Queue updates live for every role. Therapist sees treatment actions; receptionist manages flow.',
                style: TextStyle(color: p.papyrus.withValues(alpha: 0.7), fontSize: 10.5),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _QueueRow extends StatelessWidget {
  final Map<String, Object?> row;
  final AppController app;
  final VoidCallback onOpen;
  final VoidCallback onStart;
  final VoidCallback onDone;
  final VoidCallback onRemove;

  const _QueueRow({
    required this.row,
    required this.app,
    required this.onOpen,
    required this.onStart,
    required this.onDone,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final p = app.config.palette;
    final status = textOr(row['status']);
    final color = switch (status) {
      'waiting' => p.gold,
      'in_session' => p.hudCyan,
      'done' => p.okGreen,
      _ => p.inkSoft,
    };
    final canManage = app.can('queue.manage') || app.can('treatment.complete');
    return PapyrusCard(
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: color.withValues(alpha: 0.16),
                child: Text(
                  textOr(row['name']).isEmpty
                      ? '?'
                      : textOr(row['name'])[0].toUpperCase(),
                  style: TextStyle(
                      color: color, fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(textOr(row['name']),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: p.ink,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800)),
                    Text(
                        '${textOr(row['diagnosis'], 'No diagnosis')} • ${numOr(row['total_sessions']).toInt()} sessions',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.inkSoft, fontSize: 10.5)),
                  ],
                ),
              ),
              StatusChip(
                label: status.replaceAll('_', ' ').toUpperCase(),
                color: color,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              HudButton(
                label: 'Open',
                icon: Icons.open_in_new,
                style: HudButtonStyle.ghost,
                onPressed: onOpen,
              ),
              if (status == 'waiting')
                HudButton(
                  label: 'Start',
                  icon: Icons.play_arrow_rounded,
                  style: HudButtonStyle.primary,
                  onPressed: canManage ? onStart : null,
                ),
              if (status == 'in_session')
                HudButton(
                  label: 'Done',
                  icon: Icons.check,
                  style: HudButtonStyle.gold,
                  onPressed: canManage ? onDone : null,
                ),
              HudButton(
                label: 'Remove',
                icon: Icons.close,
                style: HudButtonStyle.danger,
                onPressed: canManage ? onRemove : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================== TREATMENT PAGE
class TreatmentPage extends StatefulWidget {
  const TreatmentPage({super.key});

  @override
  State<TreatmentPage> createState() => _TreatmentPageState();
}

class _TreatmentPageState extends State<TreatmentPage> {
  Future<Map<String, Object?>>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<Map<String, Object?>> _load() async {
    final app = AppScope.of(context);
    final queue = await app.db.queueToday();
    final sessions = await app.db.sessionsToday();
    final assigned = queue.where((q) => q['status'] != 'done').toList();
    return {'assigned': assigned, 'sessions': sessions};
  }

  void _reload(AppController app) {
    setState(() => _future = _load());
  }

  Future<void> _open(AppController app, String patientId) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) =>
          PatientProfilePage(controller: app, patientId: patientId),
    ));
    _reload(app);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = app.config.palette;
    return FutureBuilder<Map<String, Object?>>(
      future: _future,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Padding(
            padding: EdgeInsets.all(30),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final assigned =
            (snap.data!['assigned'] as List?)?.cast<Map<String, Object?>>() ??
                const [];
        final sessions =
            (snap.data!['sessions'] as List?)?.cast<Map<String, Object?>>() ??
                const [];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HudFrame(
              color: p.hudCyan,
              glow: true,
              child: Row(
                children: [
                  Icon(Icons.medical_services_outlined,
                      color: p.hudCyan, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ROLE: ${app.roleDef.label} • TREATMENT ONLY. Billing is hidden from this console.',
                      style: TextStyle(color: p.papyrus, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SectionLabel('Assigned Today',
                trailing: '${assigned.length} PATIENTS'),
            const SizedBox(height: 10),
            if (assigned.isEmpty)
              const PapyrusCard(
                child: EmptyState(
                  message: 'No patients assigned right now.',
                  icon: Icons.event_available_outlined,
                ),
              )
            else
              ...assigned.map((q) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: PapyrusCard(
                      onTap: () => _open(app, textOr(q['patient_id'])),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundColor: p.hudTeal.withValues(alpha: 0.16),
                            child: Icon(Icons.person, size: 16, color: p.hudTeal),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(textOr(q['name']),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: p.ink,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800)),
                                Text(
                                    textOr(q['diagnosis'], 'No diagnosis'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: p.inkSoft, fontSize: 10.5)),
                              ],
                            ),
                          ),
                          StatusChip(
                            label: textOr(q['status'])
                                .replaceAll('_', ' ')
                                .toUpperCase(),
                            color: textOr(q['status']) == 'waiting'
                                ? p.gold
                                : p.hudCyan,
                          ),
                        ],
                      ),
                    ),
                  )),
            const SizedBox(height: 14),
            SectionLabel('Completed Today',
                trailing: '${sessions.length} SESSIONS'),
            const SizedBox(height: 10),
            if (sessions.isEmpty)
              PapyrusCard(
                child: Text('No sessions completed yet today.',
                    style: TextStyle(color: p.inkSoft, fontSize: 12)),
              )
            else
              ...sessions.map((s) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: PapyrusCard(
                      padding: const EdgeInsets.all(11),
                      child: Row(
                        children: [
                          Icon(Icons.check_circle_outline,
                              color: p.okGreen, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(textOr(s['name']),
                                    style: TextStyle(
                                        color: p.ink,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700)),
                                Text(
                                  'Session ${textOr(s['session_no'])} • ${textOr(s['modality'], '—')} • Recovery ${numOr(s['recovery_pct']).toStringAsFixed(0)}%',
                                  style: TextStyle(
                                      color: p.inkSoft, fontSize: 10),
                                ),
                              ],
                            ),
                          ),
                          StatusChip(
                            label: '+${(numOr(s['pain_before']) - numOr(s['pain_after'])).toStringAsFixed(0)} pain',
                            color: p.okGreen,
                          ),
                        ],
                      ),
                    ),
                  )),
          ],
        );
      },
    );
  }
}

// ================================================================= ACCOUNTS PAGE
class AccountsPage extends StatefulWidget {
  const AccountsPage({super.key});

  @override
  State<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends State<AccountsPage> {
  Future<Map<String, Object?>>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  Future<Map<String, Object?>> _load() async {
    final app = AppScope.of(context);
    final db = app.db;
    final summary = await db.accountsSummary();
    final unsettled = await db.unsettledToday();
    final locked = await db.isCashLockedToday();
    final sessions = await db.sessionsToday();
    return {
      'summary': summary,
      'unsettled': unsettled,
      'locked': locked,
      'sessions': sessions,
    };
  }

  void _reload(AppController app) {
    app.refresh();
    setState(() => _future = _load());
  }

  Future<void> _lock(AppController app) async {
    final blocking = await app.db.unsettledToday();
    if (blocking.isNotEmpty) {
      if (!mounted) return;
      final p = app.config.palette;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: p.papyrus,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: p.alertRed),
          ),
          title: Row(
            children: [
              Icon(Icons.lock, color: p.alertRed),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Cash Closing Blocked',
                    style: TextStyle(color: p.ink, fontSize: 15)),
              ),
            ],
          ),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Settle these completed sessions before locking:',
                  style: TextStyle(color: p.inkSoft, fontSize: 12.5),
                ),
                const SizedBox(height: 8),
                ...blocking.map((b) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Icon(Icons.error_outline,
                              size: 13, color: p.alertRed),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${textOr(b['name'])} • ${app.config.money(numOr(b['amount']))}',
                              style:
                                  TextStyle(color: p.ink, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    )),
              ],
            ),
          ),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: p.alertRed),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Settle Now'),
            ),
          ],
        ),
      );
      return;
    }
    final ok = await app.db.lockDailyCash();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok
            ? 'Daily cash locked successfully.'
            : 'Unable to lock — unsettled sessions remain.'),
      ),
    );
    _reload(app);
  }

  Future<void> _unlock(AppController app) async {
    await app.db.unlockDailyCash();
    _reload(app);
  }

  Future<void> _collect(AppController app, int id) async {
    await app.db.collectPayment(id);
    _reload(app);
  }

  Future<void> _due(AppController app, int id) async {
    await app.db.markDue(id);
    _reload(app);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = app.config.palette;
    return FutureBuilder<Map<String, Object?>>(
      future: _future,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Padding(
            padding: EdgeInsets.all(30),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final summary =
            (snap.data!['summary'] as Map?)?.cast<String, num>() ??
                const <String, num>{};
        final unsettled =
            (snap.data!['unsettled'] as List?)?.cast<Map<String, Object?>>() ??
                const [];
        final locked = snap.data!['locked'] == true;
        final sessions =
            (snap.data!['sessions'] as List?)?.cast<Map<String, Object?>>() ??
                const [];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: MetricCard(
                    label: 'Collected Today',
                    value: app.config.money(summary['collected'] ?? 0),
                    icon: Icons.payments_outlined,
                    accent: p.okGreen,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricCard(
                    label: 'Outstanding',
                    value: app.config.money(summary['outstanding'] ?? 0),
                    icon: Icons.error_outline,
                    accent: (summary['outstanding'] ?? 0) > 0
                        ? p.alertRed
                        : p.okGreen,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricCard(
                    label: 'Charged Today',
                    value: app.config.money(summary['charged'] ?? 0),
                    icon: Icons.receipt_long,
                    accent: p.gold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            HudFrame(
              color: locked ? p.okGreen : p.gold,
              glow: true,
              child: Row(
                children: [
                  Icon(locked ? Icons.lock : Icons.lock_open,
                      color: locked ? p.okGreen : p.gold, size: 20),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          locked
                              ? 'DAILY CASH LOCKED'
                              : 'DAILY CASH OPEN',
                          style: TextStyle(
                              color: locked ? p.okGreen : p.gold,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1),
                        ),
                        Text(
                          locked
                              ? 'Closing complete for today.'
                              : '${unsettled.length} unsettled session(s) blocking closing.',
                          style: TextStyle(
                              color: p.papyrus.withValues(alpha: 0.75),
                              fontSize: 10.5),
                        ),
                      ],
                    ),
                  ),
                  if (!locked)
                    HudButton(
                      label: 'Lock Daily Cash',
                      icon: Icons.lock_outline,
                      style: HudButtonStyle.gold,
                      onPressed: app.can('cash.close') ? () => _lock(app) : null,
                    )
                  else if (app.isAdmin)
                    HudButton(
                      label: 'Override',
                      icon: Icons.lock_open,
                      style: HudButtonStyle.ghost,
                      onPressed: () => _unlock(app),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SectionLabel('Red Alert • Unsettled Sessions',
                trailing: '${unsettled.length} PENDING'),
            const SizedBox(height: 10),
            if (unsettled.isEmpty)
              PapyrusCard(
                child: Row(
                  children: [
                    Icon(Icons.verified, color: p.okGreen, size: 18),
                    const SizedBox(width: 8),
                    Text('All completed sessions are settled.',
                        style: TextStyle(color: p.inkSoft, fontSize: 12)),
                  ],
                ),
              )
            else
              ...unsettled.map((u) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _UnsettledRow(
                      entry: u,
                      app: app,
                      onCollect: () => _collect(app, numOr(u['id']).toInt()),
                      onDue: () => _due(app, numOr(u['id']).toInt()),
                    ),
                  )),
            const SizedBox(height: 14),
            SectionLabel('Session Log Today',
                trailing: '${sessions.length} SESSIONS'),
            const SizedBox(height: 10),
            PapyrusCard(
              child: sessions.isEmpty
                  ? Text('No sessions logged today.',
                      style: TextStyle(color: p.inkSoft, fontSize: 12))
                  : Column(
                      children: sessions
                          .map((s) => _DetailRow(
                                label:
                                    '${textOr(s['name'])} • #${textOr(s['session_no'])}',
                                value: app.config.money(numOr(s['fee'])),
                              ))
                          .toList(),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _UnsettledRow extends StatelessWidget {
  final Map<String, Object?> entry;
  final AppController app;
  final VoidCallback onCollect;
  final VoidCallback onDue;

  const _UnsettledRow({
    required this.entry,
    required this.app,
    required this.onCollect,
    required this.onDue,
  });

  @override
  Widget build(BuildContext context) {
    final p = app.config.palette;
    return HudFrame(
      color: p.alertRed,
      padding: const EdgeInsets.all(10),
      fill: LinearGradient(colors: [
        p.alertRed.withValues(alpha: 0.12),
        p.canvasTeal.withValues(alpha: 0.3),
      ]),
      child: Row(
        children: [
          Icon(Icons.notifications_active, color: p.alertRed, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${textOr(entry['name'])} • Session ${textOr(entry['session_no'], '?')}',
                  style: TextStyle(
                      color: p.papyrus,
                      fontSize: 12,
                      fontWeight: FontWeight.w700),
                ),
                Text(
                  'Session Done • বিল বাকি: ${app.config.money(numOr(entry['amount']))}',
                  style: TextStyle(color: p.hudCyan, fontSize: 10.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          HudButton(
            label: 'Collect',
            icon: Icons.payments,
            style: HudButtonStyle.primary,
            onPressed: app.can('billing.collect') ? onCollect : null,
          ),
          const SizedBox(width: 6),
          HudButton(
            label: 'Due',
            style: HudButtonStyle.ghost,
            onPressed: app.can('billing.due') ? onDue : null,
          ),
        ],
      ),
    );
  }
}

// =================================================================== BACKUP PAGE
class BackupPage extends StatefulWidget {
  const BackupPage({super.key});

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  final _endpoint = TextEditingController();
  String _lastBackup = '—';
  String _deviceId = '—';
  bool _busy = false;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final app = AppScope.of(context);
    _endpoint.text = app.config.aspcenterEndpoint;
    _loadMeta(app);
  }

  Future<void> _loadMeta(AppController app) async {
    final last = await app.db.getMeta('last_backup_at');
    var device = await app.db.getMeta('device_id');
    if (device == null) {
      device = 'ALSHEFA-${DateTime.now().millisecondsSinceEpoch}';
      await app.db.setMeta('device_id', device);
    }
    if (!mounted) return;
    setState(() {
      _lastBackup = last ?? '—';
      _deviceId = device!;
    });
  }

  @override
  void dispose() {
    _endpoint.dispose();
    super.dispose();
  }

  Future<void> _createBackup(AppController app) async {
    setState(() => _busy = true);
    try {
      final json = await app.db.buildBackupJson();
      await Clipboard.setData(ClipboardData(text: json));
      final path = await app.db.autoBackup();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(path == null
              ? 'Backup JSON copied to clipboard.'
              : 'Backup saved: $path (also copied)'),
        ),
      );
      await _loadMeta(app);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore(AppController app) async {
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Select Al-Shefa backup JSON',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      await app.db.restoreBackupJson(utf8.decode(bytes));
      app.refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup restored successfully.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Restore failed: $e')),
      );
    }
  }

  Future<void> _sync(AppController app) async {
    setState(() => _busy = true);
    try {
      final result = await app.db.syncToAspcenter(
        endpoint: _endpoint.text,
        deviceId: _deviceId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              '${result['ok'] == true ? 'Sync OK' : 'Sync failed'} • ${result['message']}'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = app.config.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: MetricCard(
                label: 'Last Backup',
                value: _shortDate(_lastBackup),
                icon: Icons.save_outlined,
                accent: p.okGreen,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: MetricCard(
                label: 'Device ID',
                value: _deviceId,
                icon: Icons.devices_other,
                accent: p.hudCyan,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        PapyrusCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionLabel('Local Encrypted Backup'),
              const SizedBox(height: 10),
              Text(
                'All tables are serialized to JSON, AES-encrypted with pointycastle, and ready for restore or aspcenter sync. Automatic backups run every 30 minutes while the app is open.',
                style: TextStyle(color: p.inkSoft, fontSize: 12, height: 1.4),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  HudButton(
                    label: _busy ? 'Working...' : 'Create Backup',
                    icon: Icons.save_alt,
                    style: HudButtonStyle.gold,
                    onPressed: _busy ? null : () => _createBackup(app),
                  ),
                  HudButton(
                    label: 'Restore Backup',
                    icon: Icons.restore,
                    style: HudButtonStyle.ghost,
                    onPressed: _busy ? null : () => _restore(app),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        PapyrusCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionLabel('aspcenter Cloud Sync'),
              const SizedBox(height: 10),
              HudTextField(
                controller: _endpoint,
                label: 'aspcenter Endpoint URL',
                hint: 'https://aspcenter.example.com/api/sync',
                prefixIcon: Icons.cloud_outlined,
              ),
              const SizedBox(height: 12),
              HudButton(
                label: _busy ? 'Syncing...' : 'Sync Now (Encrypted)',
                icon: Icons.cloud_sync,
                style: HudButtonStyle.primary,
                expand: true,
                onPressed: _busy ? null : () => _sync(app),
              ),
              const SizedBox(height: 6),
              Text(
                'Payload is AES-256-CBC encrypted before upload.',
                style: TextStyle(color: p.inkSoft, fontSize: 10.5),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _shortDate(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return '—';
    return AppTheme.fmtDate(d);
  }
}

// ==================================================================== STAFF PAGE
class StaffPage extends StatefulWidget {
  const StaffPage({super.key});

  @override
  State<StaffPage> createState() => _StaffPageState();
}

class _StaffPageState extends State<StaffPage> {
  Future<Map<String, num>>? _counts;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _counts ??= _loadCounts(AppScope.of(context));
  }

  Future<Map<String, num>> _loadCounts(AppController app) async {
    final summary = await app.db.accountsSummary();
    return {
      'patients': summary['patients'] ?? 0,
      'sessions': summary['sessions'] ?? 0,
      'outstanding': summary['outstanding'] ?? 0,
    };
  }

  Future<void> _unlock(AppController app) async {
    await app.db.unlockDailyCash();
    app.refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Daily cash override applied.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = app.config.palette;
    final roles = app.config.roles.values.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FutureBuilder<Map<String, num>>(
          future: _counts,
          builder: (context, snap) {
            final s = snap.data ?? const {'patients': 0, 'sessions': 0, 'outstanding': 0};
            return Row(
              children: [
                Expanded(
                  child: MetricCard(
                    label: 'Patients',
                    value: '${s['patients']}',
                    icon: Icons.groups_rounded,
                    accent: p.hudTeal,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricCard(
                    label: 'Sessions',
                    value: '${s['sessions']}',
                    icon: Icons.medical_services_outlined,
                    accent: p.hudCyan,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: MetricCard(
                    label: 'Outstanding',
                    value: app.config.money(s['outstanding'] ?? 0),
                    icon: Icons.error_outline,
                    accent: (s['outstanding'] ?? 0) > 0 ? p.alertRed : p.okGreen,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        SectionLabel('Role Access Control', trailing: '${roles.length} ROLES'),
        const SizedBox(height: 10),
        ...roles.map((r) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PapyrusCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.shield_outlined, color: p.hudTeal, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${r.label}  •  ${r.labelBn}',
                            style: TextStyle(
                                color: p.ink,
                                fontSize: 13,
                                fontWeight: FontWeight.w800),
                          ),
                        ),
                        StatusChip(
                          label: r.key == app.role
                              ? 'ACTIVE'
                              : (app.isAdmin ? 'PIN ${r.pin}' : 'PROTECTED'),
                          color: r.key == app.role ? p.okGreen : p.gold,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: r.permissions
                          .map((perm) => StatusChip(
                                label: perm,
                                color: perm == '*'
                                    ? p.hudTeal
                                    : p.inkSoft,
                              ))
                          .toList(),
                    ),
                  ],
                ),
              ),
            )),
        const SizedBox(height: 6),
        HudFrame(
          color: p.alertRed,
          glow: true,
          child: Row(
            children: [
              Icon(Icons.admin_panel_settings_outlined,
                  color: p.alertRed, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Admin override: unlock today\'s cash closing lock.',
                  style: TextStyle(color: p.papyrus, fontSize: 11.5),
                ),
              ),
              HudButton(
                label: 'Unlock Cash',
                icon: Icons.lock_open,
                style: HudButtonStyle.danger,
                onPressed: () => _unlock(app),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: Text(
            '${app.config.appName} • v1.0.0 • offline-first SQLite + aspcenter',
            style: TextStyle(
                color: p.papyrus.withValues(alpha: 0.5), fontSize: 10),
          ),
        ),
      ],
    );
  }
}
