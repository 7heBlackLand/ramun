import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

Color _hex(String? value, Color fallback) {
  if (value == null || value.isEmpty) return fallback;
  var v = value.replaceAll('#', '').trim();
  if (v.length == 6) v = 'FF$v';
  final parsed = int.tryParse(v, radix: 16);
  return parsed == null ? fallback : Color(parsed);
}

class Palette extends ThemeExtension<Palette> {
  final Color canvasDark;
  final Color canvasTeal;
  final Color hudTeal;
  final Color hudCyan;
  final Color gold;
  final Color papyrus;
  final Color papyrusAlt;
  final Color ink;
  final Color inkSoft;
  final Color alertRed;
  final Color okGreen;

  const Palette({
    required this.canvasDark,
    required this.canvasTeal,
    required this.hudTeal,
    required this.hudCyan,
    required this.gold,
    required this.papyrus,
    required this.papyrusAlt,
    required this.ink,
    required this.inkSoft,
    required this.alertRed,
    required this.okGreen,
  });

  static const Palette fallback = Palette(
    canvasDark: Color(0xFF0B1E22),
    canvasTeal: Color(0xFF102A2E),
    hudTeal: Color(0xFF18A999),
    hudCyan: Color(0xFF26A6A8),
    gold: Color(0xFFD4AF37),
    papyrus: Color(0xFFF3EAD8),
    papyrusAlt: Color(0xFFEFE5CE),
    ink: Color(0xFF1F2421),
    inkSoft: Color(0xFF4A463F),
    alertRed: Color(0xFFE5484D),
    okGreen: Color(0xFF2F9E6E),
  );

  factory Palette.fromJson(Map<String, dynamic>? json) {
    if (json == null) return fallback;
    return Palette(
      canvasDark: _hex(json['canvas_dark'] as String?, fallback.canvasDark),
      canvasTeal: _hex(json['canvas_teal'] as String?, fallback.canvasTeal),
      hudTeal: _hex(json['hud_teal'] as String?, fallback.hudTeal),
      hudCyan: _hex(json['hud_cyan'] as String?, fallback.hudCyan),
      gold: _hex(json['gold'] as String?, fallback.gold),
      papyrus: _hex(json['papyrus'] as String?, fallback.papyrus),
      papyrusAlt: _hex(json['papyrus_alt'] as String?, fallback.papyrusAlt),
      ink: _hex(json['ink'] as String?, fallback.ink),
      inkSoft: _hex(json['ink_soft'] as String?, fallback.inkSoft),
      alertRed: _hex(json['alert_red'] as String?, fallback.alertRed),
      okGreen: _hex(json['ok_green'] as String?, fallback.okGreen),
    );
  }

  @override
  Palette copyWith({
    Color? canvasDark,
    Color? canvasTeal,
    Color? hudTeal,
    Color? hudCyan,
    Color? gold,
    Color? papyrus,
    Color? papyrusAlt,
    Color? ink,
    Color? inkSoft,
    Color? alertRed,
    Color? okGreen,
  }) {
    return Palette(
      canvasDark: canvasDark ?? this.canvasDark,
      canvasTeal: canvasTeal ?? this.canvasTeal,
      hudTeal: hudTeal ?? this.hudTeal,
      hudCyan: hudCyan ?? this.hudCyan,
      gold: gold ?? this.gold,
      papyrus: papyrus ?? this.papyrus,
      papyrusAlt: papyrusAlt ?? this.papyrusAlt,
      ink: ink ?? this.ink,
      inkSoft: inkSoft ?? this.inkSoft,
      alertRed: alertRed ?? this.alertRed,
      okGreen: okGreen ?? this.okGreen,
    );
  }

  @override
  Palette lerp(covariant ThemeExtension<Palette>? other, double t) {
    if (other is! Palette) return this;
    return Palette(
      canvasDark: Color.lerp(canvasDark, other.canvasDark, t)!,
      canvasTeal: Color.lerp(canvasTeal, other.canvasTeal, t)!,
      hudTeal: Color.lerp(hudTeal, other.hudTeal, t)!,
      hudCyan: Color.lerp(hudCyan, other.hudCyan, t)!,
      gold: Color.lerp(gold, other.gold, t)!,
      papyrus: Color.lerp(papyrus, other.papyrus, t)!,
      papyrusAlt: Color.lerp(papyrusAlt, other.papyrusAlt, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      inkSoft: Color.lerp(inkSoft, other.inkSoft, t)!,
      alertRed: Color.lerp(alertRed, other.alertRed, t)!,
      okGreen: Color.lerp(okGreen, other.okGreen, t)!,
    );
  }
}

class AppTheme {
  static ThemeData build(Palette p) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: p.hudTeal,
        brightness: Brightness.dark,
        surface: p.canvasDark,
      ),
      scaffoldBackgroundColor: p.canvasDark,
      splashFactory: InkSparkle.splashFactory,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: p.ink,
        displayColor: p.ink,
      ),
      dividerColor: p.gold.withValues(alpha: 0.35),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.55),
        hintStyle: TextStyle(color: p.inkSoft.withValues(alpha: 0.7)),
        labelStyle: TextStyle(color: p.inkSoft),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: p.gold.withValues(alpha: 0.5)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: p.gold.withValues(alpha: 0.45)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: p.hudTeal, width: 1.6),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
    );
  }

  static String fmtDate(DateTime d) => DateFormat('dd MMM yyyy').format(d);
  static String fmtDateShort(DateTime d) => DateFormat('dd MMM').format(d);
  static String fmtDateTime(DateTime d) =>
      DateFormat('dd MMM yyyy, hh:mm a').format(d);
  static String fmtTime(DateTime d) => DateFormat('hh:mm a').format(d);
  static String money(num value, String symbol) =>
      '$symbol${value.toStringAsFixed(value == value.roundToDouble() ? 0 : 2)}';
}

Map<String, IconData> _icons = const {
  'person_add': Icons.person_add_alt_1,
  'groups': Icons.groups_rounded,
  'queue': Icons.groups_2_outlined,
  'medical_services': Icons.medical_services_outlined,
  'account_balance_wallet': Icons.account_balance_wallet_outlined,
  'menu_book': Icons.menu_book_rounded,
  'science': Icons.science_outlined,
  'cloud_sync': Icons.cloud_sync_outlined,
  'badge': Icons.badge_outlined,
  'dashboard': Icons.space_dashboard_outlined,
  'healing': Icons.healing_rounded,
  'payments': Icons.payments_outlined,
  'insights': Icons.insights_rounded,
  'event': Icons.event_available_outlined,
  'bolt': Icons.bolt_rounded,
  'shield': Icons.shield_outlined,
};

IconData iconFor(String name) => _icons[name] ?? Icons.widgets_outlined;

class _HudFramePainter extends CustomPainter {
  final Color color;
  final double radius;
  final double bracket;
  final bool glow;

  _HudFramePainter({
    required this.color,
    required this.radius,
    required this.bracket,
    required this.glow,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(1),
      Radius.circular(radius),
    );
    if (glow) {
      final glowPaint = Paint()
        ..color = color.withValues(alpha: 0.20)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
      canvas.drawRRect(rrect, glowPaint);
    }
    final border = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawRRect(rrect, border);

    final inner = Paint()
      ..color = color.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    canvas.drawRRect(rrect.deflate(4), inner);

    final corner = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final b = math.min(bracket, math.min(size.width, size.height) / 3);
    final rs = Radius.circular(radius);
    final left = 1.0, top = 1.0, right = size.width - 1, bottom = size.height - 1;

    // Top-left
    canvas.drawLine(Offset(left, top + rs.y + b), Offset(left, top + rs.y), corner);
    canvas.drawLine(Offset(left + rs.x, top), Offset(left + rs.x + b, top), corner);
    // Top-right
    canvas.drawLine(Offset(right - rs.x - b, top), Offset(right - rs.x, top), corner);
    canvas.drawLine(Offset(right, top + rs.y), Offset(right, top + rs.y + b), corner);
    // Bottom-left
    canvas.drawLine(Offset(left, bottom - rs.y - b), Offset(left, bottom - rs.y), corner);
    canvas.drawLine(Offset(left + rs.x, bottom), Offset(left + rs.x + b, bottom), corner);
    // Bottom-right
    canvas.drawLine(Offset(right - rs.x - b, bottom), Offset(right - rs.x, bottom), corner);
    canvas.drawLine(Offset(right, bottom - rs.y), Offset(right, bottom - rs.y - b), corner);
  }

  @override
  bool shouldRepaint(covariant _HudFramePainter old) =>
      old.color != color ||
      old.radius != radius ||
      old.bracket != bracket ||
      old.glow != glow;
}

class HudFrame extends StatelessWidget {
  final Widget child;
  final Color? color;
  final double radius;
  final double bracket;
  final EdgeInsetsGeometry padding;
  final bool glow;
  final Gradient? fill;

  const HudFrame({
    super.key,
    required this.child,
    this.color,
    this.radius = 14,
    this.bracket = 16,
    this.padding = const EdgeInsets.all(12),
    this.glow = false,
    this.fill,
  });

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    final c = color ?? p.hudTeal;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: fill,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: CustomPaint(
        painter: _HudFramePainter(
          color: c,
          radius: radius,
          bracket: bracket,
          glow: glow,
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class _GrainPainter extends CustomPainter {
  final Color ink;
  _GrainPainter(this.ink);

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(1337);
    final fiber = Paint()
      ..strokeWidth = 0.7
      ..strokeCap = StrokeCap.round;
    final count = (size.width * size.height / 900).clamp(40, 420).toInt();
    for (var i = 0; i < count; i++) {
      final x = rnd.nextDouble() * size.width;
      final y = rnd.nextDouble() * size.height;
      final len = 4 + rnd.nextDouble() * 18;
      final slant = (rnd.nextDouble() - 0.5) * 3;
      fiber.color = ink.withValues(alpha: 0.02 + rnd.nextDouble() * 0.05);
      canvas.drawLine(Offset(x, y), Offset(x + len, y + slant), fiber);
    }
    final fleck = Paint();
    for (var i = 0; i < count ~/ 3; i++) {
      final x = rnd.nextDouble() * size.width;
      final y = rnd.nextDouble() * size.height;
      fleck.color = ink.withValues(alpha: 0.035);
      canvas.drawCircle(Offset(x, y), 0.5 + rnd.nextDouble(), fleck);
    }
  }

  @override
  bool shouldRepaint(covariant _GrainPainter old) => old.ink != ink;
}

class PapyrusCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? borderColor;
  final bool glow;
  final VoidCallback? onTap;

  const PapyrusCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.radius = 16,
    this.borderColor,
    this.glow = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    final border = borderColor ?? p.gold;
    final content = CustomPaint(
      painter: _GrainPainter(p.ink),
      child: Padding(padding: padding, child: child),
    );
    final card = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.papyrus, p.papyrusAlt],
        ),
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: border.withValues(alpha: glow ? 0.35 : 0.16),
            blurRadius: glow ? 18 : 10,
            spreadRadius: glow ? 1 : 0,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          children: [
            Positioned.fill(child: content),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    border: Border.all(
                      color: border.withValues(alpha: 0.55),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (onTap == null) return card;
    return InkWell(
      borderRadius: BorderRadius.circular(radius),
      onTap: onTap,
      child: card,
    );
  }
}

class PillDots extends StatelessWidget {
  final int count;
  final int index;
  final Color active;
  final Color inactive;

  const PillDots({
    super.key,
    required this.count,
    required this.index,
    required this.active,
    required this.inactive,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(count, (i) {
        final isActive = i == index;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          height: 7,
          width: isActive ? 24 : 8,
          decoration: BoxDecoration(
            color: isActive ? active : inactive.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(6),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: active.withValues(alpha: 0.6),
                      blurRadius: 8,
                    )
                  ]
                : null,
          ),
        );
      }),
    );
  }
}

enum HudButtonStyle { primary, gold, danger, ghost }

class HudButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final HudButtonStyle style;
  final bool expand;

  const HudButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.style = HudButtonStyle.primary,
    this.expand = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    late final Color base;
    late final Color fg;
    switch (style) {
      case HudButtonStyle.primary:
        base = p.hudTeal;
        fg = const Color(0xFF04201F);
      case HudButtonStyle.gold:
        base = p.gold;
        fg = const Color(0xFF221C05);
      case HudButtonStyle.danger:
        base = p.alertRed;
        fg = Colors.white;
      case HudButtonStyle.ghost:
        base = Colors.transparent;
        fg = p.hudTeal;
    }
    final disabled = onPressed == null;
    final child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 17, color: disabled ? fg.withValues(alpha: 0.4) : fg),
          const SizedBox(width: 7),
        ],
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: disabled ? fg.withValues(alpha: 0.4) : fg,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
    return Opacity(
      opacity: disabled ? 0.55 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: style == HudButtonStyle.ghost
              ? null
              : LinearGradient(
                  colors: [base, base.withValues(alpha: 0.75)],
                ),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: style == HudButtonStyle.ghost
                ? p.hudTeal.withValues(alpha: 0.6)
                : base.withValues(alpha: 0.9),
          ),
          boxShadow: style == HudButtonStyle.ghost || disabled
              ? null
              : [
                  BoxShadow(
                    color: base.withValues(alpha: 0.35),
                    blurRadius: 12,
                    offset: const Offset(0, 3),
                  )
                ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class HudTextField extends StatelessWidget {
  final TextEditingController? controller;
  final String label;
  final String? hint;
  final int maxLines;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final String? Function(String?)? validator;
  final bool obscureText;
  final IconData? prefixIcon;

  const HudTextField({
    super.key,
    this.controller,
    required this.label,
    this.hint,
    this.maxLines = 1,
    this.keyboardType,
    this.onChanged,
    this.validator,
    this.obscureText = false,
    this.prefixIcon,
  });

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    return TextFormField(
      controller: controller,
      maxLines: obscureText ? 1 : maxLines,
      keyboardType: keyboardType,
      onChanged: onChanged,
      validator: validator,
      obscureText: obscureText,
      style: TextStyle(color: p.ink, fontSize: 14),
      cursorColor: p.hudTeal,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon:
            prefixIcon == null ? null : Icon(prefixIcon, color: p.inkSoft, size: 18),
        labelStyle: TextStyle(color: p.inkSoft, fontSize: 13),
        hintStyle: TextStyle(color: p.inkSoft.withValues(alpha: 0.55), fontSize: 13),
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  final String text;
  final String? trailing;
  final Color? color;

  const SectionLabel(this.text, {super.key, this.trailing, this.color});

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    final c = color ?? p.gold;
    return Row(
      children: [
        Container(width: 14, height: 2, color: c),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text.toUpperCase(),
            style: TextStyle(
              color: c,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.6,
            ),
          ),
        ),
        if (trailing != null)
          Text(
            trailing!,
            style: TextStyle(
              color: c.withValues(alpha: 0.8),
              fontSize: 11,
              letterSpacing: 0.8,
            ),
          ),
      ],
    );
  }
}

class MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final String? sub;
  final IconData? icon;
  final Color? accent;

  const MetricCard({
    super.key,
    required this.label,
    required this.value,
    this.sub,
    this.icon,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    final a = accent ?? p.hudTeal;
    return PapyrusCard(
      padding: const EdgeInsets.all(12),
      borderColor: a,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: a),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.inkSoft,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: p.ink,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
          ),
          if (sub != null) ...[
            const SizedBox(height: 4),
            Text(
              sub!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.inkSoft, fontSize: 10.5),
            ),
          ],
        ],
      ),
    );
  }
}

class AlertBadge extends StatelessWidget {
  final String text;
  final IconData icon;
  final Color color;

  const AlertBadge({
    super.key,
    required this.text,
    this.icon = Icons.warning_amber_rounded,
    this.color = const Color(0xFFE5484D),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 10)
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const StatusChip({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final String message;
  final IconData icon;
  const EmptyState({super.key, required this.message, this.icon = Icons.inbox_outlined});

  @override
  Widget build(BuildContext context) {
    final p = Theme.of(context).extension<Palette>() ?? Palette.fallback;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: p.hudTeal.withValues(alpha: 0.6)),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: p.inkSoft, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}
