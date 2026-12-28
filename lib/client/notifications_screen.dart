import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../audio/speaker_button.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../staff/models.dart' show parseDateTime, shortDate, timeOfDay;
import '../theme.dart';
import '../ui/common.dart';

/// The bell in the member's top bar, with how many notifications are new.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key, required this.unread, required this.onPressed});
  final int unread;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('notifications'),
    tooltip: t('Notifications'),
    onPressed: onPressed,
    icon: Badge(
      isLabelVisible: unread > 0,
      backgroundColor: Brand.red,
      label: Text(unread > 99 ? '99+' : '$unread'),
      child: const Icon(Icons.notifications_outlined),
    ),
  );
}

/// Loan decisions, offers, payments and reminders, newest first
/// (get_notifications). The server marks them read once they are shown here.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>>? _rows;
  String? _error;

  /// The long ones that have been tapped open.
  final _open = <int>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final rows = await ServicesScope.of(context).client.notifications();
      if (mounted) setState(() => _rows = rows);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    }
  }

  static String _when(String value) {
    final d = parseDateTime(value);
    return d == null ? '' : '${shortDate(d)}, ${timeOfDay(d)}';
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      appBar: AppBar(title: Text(t('Notifications')), actions: const [SpeakerButton(intro: 'notifications')]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          key: const Key('notifications-list'),
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null)
              MessageBox(
                text: _error!,
                action: TextButton(onPressed: _load, child: Text(t('Retry'))),
              )
            else if (rows == null)
              const Loading()
            else if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 60),
                child: Column(
                  children: [
                    Icon(Icons.notifications_none, size: 90, color: Brand.muted.withValues(alpha: 0.4)),
                    const SizedBox(height: 12),
                    Text(t('No notifications yet'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            for (final n in rows ?? const <Map<String, dynamic>>[]) _card(n),
          ],
        ),
      ),
    );
  }

  Widget _card(Map<String, dynamic> n) {
    final isNew = n['is_new'] == true;
    final id = asInt(n['id']);
    final body = asString(n['body']).trim();
    final long = body.length > 120 || body.contains('\n');
    final open = !long || _open.contains(id);
    return Card(
      key: Key('notification-$id'),
      margin: const EdgeInsets.only(bottom: 12),
      color: isNew ? Brand.blueTint : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: long ? () => setState(() => open ? _open.remove(id) : _open.add(id)) : null,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(asString(n['title']), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  ),
                  if (isNew) ...[const SizedBox(width: 8), Badge(backgroundColor: Brand.red, label: Text(t('New')))],
                ],
              ),
              const SizedBox(height: 4),
              if (open) Text(body) else Text(body.replaceAll(RegExp(r'\s+'), ' '), maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(_when(asString(n['created_at'])), style: const TextStyle(fontSize: 12, color: Brand.muted)),
                  ),
                  if (long) Icon(open ? Icons.expand_less : Icons.expand_more, color: Brand.muted),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
