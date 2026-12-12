import 'package:flutter/material.dart';

import '../audio/speaker_button.dart';
import '../api/api_client.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../staff/models.dart' show ugx, parseDate, shortDate;
import '../theme.dart';
import '../ui/common.dart';
import 'models.dart';
import 'photo_field.dart';
import 'photo_source.dart';

/// Credit score, loan limit, and the documents that raise them: the client
/// photographs a mobile money statement, utility bill or business records.
/// Staff check each document before the score changes.
class CreditTab extends StatefulWidget {
  const CreditTab({super.key});

  @override
  State<CreditTab> createState() => _CreditTabState();
}

class _CreditTabState extends State<CreditTab> {
  CreditInfo? _info;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final info = await ServicesScope.of(context).client.creditInfo();
      if (mounted) setState(() => _info = info);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _upload(CreditDocType type) async {
    final sent = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => UploadDocScreen(type: type)));
    if (sent == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (_error != null)
            MessageBox(
              text: _error!,
              action: TextButton(onPressed: _load, child: Text(t('Retry'))),
            ),
          if (_loading && info == null) const Loading(),
          if (info != null) ...[
            Card(
              color: Brand.blueTint,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t('Credit score'), style: TextStyle(color: Brand.muted)),
                          Text(
                            '${info.scoreLabel} / 10',
                            key: const Key('credit-score'),
                            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Brand.blue),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t('Loan limit'), style: TextStyle(color: Brand.muted)),
                          Text(ugx(info.loanLimit), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (info.limitNote.isNotEmpty) ...[const SizedBox(height: 8), MessageBox(kind: MessageKind.warning, text: info.limitNote)],
            const SectionTitle('RAISE YOUR SCORE'),
            Text(t('Add a document. Staff check it, then your score and limit are updated.'), style: TextStyle(color: Brand.muted)),
            const SizedBox(height: 8),
            for (final t in info.types)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  key: Key('upload-${t.docType}'),
                  leading: const Icon(Icons.add_a_photo_outlined, color: Brand.blue),
                  title: Text(t.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(t.hint),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _upload(t),
                ),
              ),
            const SectionTitle('YOUR DOCUMENTS'),
            if (info.documents.isEmpty) Text(t('None yet.')),
            for (final d in info.documents)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  title: Text(d.label),
                  subtitle: Text(
                    [
                      if (parseDate(d.uploadedAt) != null) 'Sent ${shortDate(parseDate(d.uploadedAt)!)}',
                      if (d.reviewNote.isNotEmpty) d.reviewNote,
                    ].join('\n'),
                  ),
                  trailing: _StatusChip(text: d.statusText.isNotEmpty ? d.statusText : d.status, rejected: d.rejected),
                ),
              ),
            const SizedBox(height: 12),
            Text(t('PDF statements can be uploaded on the Nsimbi website.'), style: TextStyle(color: Brand.muted, fontSize: 13)),
          ],
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.text, required this.rejected});
  final String text;
  final bool rejected;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 120),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: rejected ? const Color(0xFFFDECEA) : Brand.surface, borderRadius: BorderRadius.circular(20)),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: rejected ? Brand.error : Brand.ink),
    ),
  );
}

/// One document photo for [type]. Pops true when the server accepted it.
class UploadDocScreen extends StatefulWidget {
  const UploadDocScreen({super.key, required this.type});
  final CreditDocType type;

  @override
  State<UploadDocScreen> createState() => _UploadDocScreenState();
}

class _UploadDocScreenState extends State<UploadDocScreen> {
  PickedPhoto? _photo;
  String? _error;
  String? _photoError;
  bool _sending = false;
  String? _done;

  Future<void> _send() async {
    final p = _photo;
    if (p == null) {
      setState(() => _photoError = t('Take or choose a photo of the document.'));
      return;
    }
    if (p.bytes.length > creditDocMaxBytes) {
      setState(() => _photoError = t('The photo is too large (max 10 MB). Take it again.'));
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final message = await ServicesScope.of(context).client.uploadCreditDoc(docType: widget.type.docType, photo: p);
      if (mounted) setState(() => _done = message.isNotEmpty ? message : t('Document received. Staff will check it.'));
    } on NetworkException catch (e) {
      if (mounted) setState(() => _error = '${e.message} ${t('Check Your documents before sending it again.')}');
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = _done;
    return Scaffold(
      appBar: AppBar(title: Text(widget.type.label), actions: const [SpeakerButton(intro: 'credit_upload')]),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (done != null) ...[
            MessageBox(kind: MessageKind.success, text: done),
            const SizedBox(height: 20),
            FilledButton(key: const Key('upload-done'), onPressed: () => Navigator.of(context).pop(true), child: Text(t('Done'))),
          ] else ...[
            if (_error != null) ...[MessageBox(text: _error!), const SizedBox(height: 12)],
            PhotoField(
              label: widget.type.label,
              hint: widget.type.hint,
              photo: _photo,
              enabled: !_sending,
              errorText: _photoError,
              onChanged: (p) => setState(() {
                _photo = p;
                _photoError = null;
              }),
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('upload-send'),
              onPressed: _sending ? null : _send,
              child: _sending
                  ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : Text(t('Upload')),
            ),
          ],
        ],
      ),
    );
  }
}
