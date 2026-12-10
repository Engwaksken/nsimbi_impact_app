import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../theme.dart';

/// A coloured message box for errors, warnings and confirmations.
class MessageBox extends StatelessWidget {
  const MessageBox({super.key, required this.text, this.kind = MessageKind.error, this.action});

  final String text;
  final MessageKind kind;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = switch (kind) {
      MessageKind.error => (const Color(0xFFFDECEA), Brand.error, Icons.error_outline),
      MessageKind.warning => (Brand.warningTint, Brand.warning, Icons.cloud_off_outlined),
      MessageKind.success => (Brand.greenTint, Brand.greenDark, Icons.check_circle_outline),
      MessageKind.info => (Brand.blueTint, Brand.blue, Icons.info_outline),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: fg),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text, style: TextStyle(color: fg, fontSize: 15)),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}

enum MessageKind { error, warning, success, info }

/// "Pending sync" label for trips not yet confirmed by the server.
class PendingChip extends StatelessWidget {
  const PendingChip({super.key, this.rejected = false});
  final bool rejected;

  @override
  Widget build(BuildContext context) {
    final color = rejected ? Brand.error : Brand.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: rejected ? const Color(0xFFFDECEA) : Brand.warningTint, borderRadius: BorderRadius.circular(20)),
      child: Text(
        rejected ? t('Needs fixing') : t('Pending sync'),
        style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12),
      ),
    );
  }
}

/// Turns any error into words for the user, and ends the session when the
/// server has rejected it.
String describeError(BuildContext context, Object e) {
  if (e is ApiException && (e.isUnauthorized || e.isForbidden)) {
    ServicesScope.of(context).auth.sessionRejected(e);
  }
  if (e is NetworkException) return e.message;
  if (e is ApiException) return e.message;
  return t('Something went wrong. Please try again.');
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(
      t(text).toUpperCase(),
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Brand.muted, letterSpacing: .4),
    ),
  );
}

class Loading extends StatelessWidget {
  const Loading({super.key});
  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()),
  );
}
