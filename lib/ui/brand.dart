import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import '../theme.dart';

/// Visual pieces of the existing Android app (res/drawable, res/values/styles),
/// built once so every screen matches it.

/// bg_brand_header / bg_brand_bar: blue to dark blue at 315 degrees.
const brandGradient = LinearGradient(
  begin: Alignment.bottomLeft,
  end: Alignment.topRight,
  colors: [Brand.blue, Brand.blueDark],
);

/// The blue hero at the top of sign-in, welcome and home, with rounded
/// bottom corners (28dp).
class BrandHeader extends StatelessWidget {
  const BrandHeader({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 20, 20, 24),
  });
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    // White clock and icons on the blue, as under an app bar.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: brandGradient,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
        ),
        padding: padding.copyWith(top: padding.top + top),
        child: child,
      ),
    );
  }
}

/// The blue toolbar of the inner screens (bg_brand_bar): white bold title.
PreferredSizeWidget brandAppBar(
  String title, {
  List<Widget>? actions,
  bool centerTitle = false,
  Widget? leading,
}) => AppBar(
  title: Text(
    title,
    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 20),
  ),
  centerTitle: centerTitle,
  leading: leading,
  actions: actions,
  flexibleSpace: const DecoratedBox(
    decoration: BoxDecoration(gradient: brandGradient),
  ),
  backgroundColor: Colors.transparent,
  foregroundColor: Colors.white,
);

/// Small caps label on blue (e.g. "SELECT YOUR LANGUAGE", "NSIMBIIMPACT").
class BrandEyebrow extends StatelessWidget {
  const BrandEyebrow(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: const TextStyle(
      color: Brand.green,
      fontSize: 12,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.2,
    ),
  );
}

/// bg_icon_* and circle_bg_*: an icon on a round tint.
class IconCircle extends StatelessWidget {
  const IconCircle(
    this.icon, {
    super.key,
    this.size = 44,
    this.background = Brand.blueTint,
    this.color = Brand.blue,
  });

  /// Solid green circle with a white icon (bg_icon_solid_green).
  const IconCircle.green(this.icon, {super.key, this.size = 44})
    : background = Brand.green,
      color = Colors.white;

  /// Solid blue circle with a white icon (bg_icon_solid_blue).
  const IconCircle.blue(this.icon, {super.key, this.size = 44})
    : background = Brand.blue,
      color = Colors.white;

  /// Light green circle (bg_icon_tint_green).
  const IconCircle.greenTint(this.icon, {super.key, this.size = 44})
    : background = Brand.greenTint,
      color = Brand.greenDark;

  final IconData icon;
  final double size;
  final Color background;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: background, shape: BoxShape.circle),
    child: Icon(icon, color: color, size: size * 0.5),
  );
}

/// bg_icon_on_brand: a round, see-through button on the blue header.
class OnBrandIconButton extends StatelessWidget {
  const OnBrandIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.buttonKey,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Key? buttonKey;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0x26FFFFFF),
    shape: const CircleBorder(),
    child: IconButton(
      key: buttonKey,
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, color: Colors.white),
    ),
  );
}

/// White card with large radius and a soft shadow (login and home hero cards).
class HeroCard extends StatelessWidget {
  const HeroCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.onTap,
  });
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    elevation: 6,
    shadowColor: const Color(0x330B1F66),
    borderRadius: BorderRadius.circular(22),
    child: InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: Padding(padding: padding, child: child),
    ),
  );
}

/// bg_chip_brand_green: a green-tint pill with dark green bold text.
class GreenChip extends StatelessWidget {
  const GreenChip(
    this.text, {
    super.key,
    this.color = Brand.greenDark,
    this.background = Brand.greenTint,
  });
  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      text,
      style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700),
    ),
  );
}

/// badge_status_*: white bold text on a status colour. The old app's "paid"
/// badge had no background (white on white); here it is green.
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.text, this.color, {super.key});

  /// The colour for a loan status, as in the old app's loan history.
  factory StatusBadge.loan(String status, String label, {Key? key}) =>
      StatusBadge(label, switch (status.toUpperCase()) {
        'OUTSTANDING' || 'ACTIVE' => const Color(0xFFFF9800),
        'OVERDUE' ||
        'DEFAULTED' ||
        'REJECTED' ||
        'DECLINED' => const Color(0xFFF44336),
        'CLEARED' => Brand.greenDark,
        _ => Brand.muted,
      }, key: key);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// A label over a bold value (FieldLabel / FieldValue).
class FieldRow extends StatelessWidget {
  const FieldRow(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Brand.muted, fontSize: 12)),
        const SizedBox(height: 3),
        Text(
          value.trim().isEmpty ? '—' : value,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

/// A white row with an icon circle, title, subtitle and arrow (menu_history_row_bg).
class MenuRow extends StatelessWidget {
  const MenuRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
    this.circle,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final Widget? circle;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      splashColor: Brand.blueTint,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 68),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              circle ?? IconCircle.green(icon),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Brand.muted,
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Brand.muted),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The red "Log out" button, with the old app's confirmation.
class LogoutButton extends StatelessWidget {
  const LogoutButton({super.key, required this.onConfirmed});
  final VoidCallback onConfirmed;

  @override
  Widget build(BuildContext context) => FilledButton(
    key: const Key('logout'),
    style: FilledButton.styleFrom(
      backgroundColor: const Color(0xFFF44336),
      minimumSize: const Size.fromHeight(52),
    ),
    onPressed: () async {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(t('Log out?')),
          content: Text(t('You will need to sign in again to use the app.')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(t('Cancel')),
            ),
            TextButton(
              key: const Key('logout-confirm'),
              onPressed: () => Navigator.pop(c, true),
              child: Text(t('Log out')),
            ),
          ],
        ),
      );
      if (ok == true) onConfirmed();
    },
    child: Text(t('Log out')),
  );
}
