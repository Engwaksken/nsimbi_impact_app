import 'package:flutter/material.dart';

import '../audio/speaker_button.dart';
import '../l10n/l10n.dart';
import '../services.dart';
import '../staff/models.dart' show ugx;
import '../theme.dart';
import '../ui/common.dart';
import 'backoffice_api.dart';
import 'widgets.dart';

String _statusLabel(String status) => switch (status) {
  'PENDING' => t('Waiting for review'),
  'INFO_REQUESTED' => t('Waiting for information'),
  'INFO_PROVIDED' => t('Information sent'),
  'OFFERED' => t('Offer sent to the client'),
  'APPROVED' => t('Waiting to be paid out'),
  _ => status,
};

/// Loans not yet paid out, newest first, that an admin may change.
class EditableLoansScreen extends StatelessWidget {
  const EditableLoansScreen({super.key});

  @override
  Widget build(BuildContext context) => BoLoadPage<List<EditableLoan>>(
    title: t('Edit loans'),
    intro: 'bo_edits',
    empty: t('No loans are waiting to be paid out.'),
    load: (c) => ServicesScope.of(c).backOffice.editableLoans(),
    build: (context, loans, reload) => [
      for (final l in loans)
        BoTile(
          key: Key('edit-${l.id}'),
          title: l.borrower,
          amount: ugx(l.amount),
          lines: [
            [t('Loan #{id}', {'id': l.id}), clientTypeLabel(l.clientType, l.loanPurpose)].where((s) => s.isNotEmpty).join(' · '),
            [l.product, l.term].where((s) => s.isNotEmpty).join(' · '),
          ],
          badge: _statusLabel(l.status),
          onTap: () => openBoAction(context, EditLoanScreen(loan: l), reload),
        ),
    ],
  );
}

/// Changes the amount, product or reason of a loan not yet paid out.
class EditLoanScreen extends StatefulWidget {
  const EditLoanScreen({super.key, required this.loan});
  final EditableLoan loan;

  @override
  State<EditLoanScreen> createState() => _EditLoanScreenState();
}

class _EditLoanScreenState extends State<EditLoanScreen> {
  late final _amount = TextEditingController(text: '${widget.loan.amount}');
  late final _reason = TextEditingController(text: widget.loan.reason);
  final _note = TextEditingController();
  late int _productId = widget.loan.productId;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    _note.dispose();
    super.dispose();
  }

  ProductChoice? get _product {
    for (final p in widget.loan.products) {
      if (p.id == _productId) return p;
    }
    return null;
  }

  Future<void> _save() async {
    final l = widget.loan;
    final amount = parseAmount(_amount.text);
    final p = _product;
    String? problem;
    if (amount == null || amount < 10000) {
      problem = t('Enter an amount of at least UGX 10,000.');
    } else if (p != null && p.minAmount > 0 && amount < p.minAmount) {
      problem = t('{product} starts at {amount}.', {'product': p.name, 'amount': ugx(p.minAmount)});
    } else if (p != null && p.maxAmount > 0 && amount > p.maxAmount) {
      problem = t('{product} allows at most {amount}.', {'product': p.name, 'amount': ugx(p.maxAmount)});
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final changed = amount != l.amount || _productId != l.productId;
    final ok = await boConfirm(
      context,
      title: t('Save the changes?'),
      message: l.makesOffer && changed
          ? t('{name} will be sent a new offer of {amount} to accept or reject before it is paid out.', {'name': l.borrower, 'amount': ugx(amount!)})
          : t('Loan #{id} will be {amount}.', {'id': l.id, 'amount': ugx(amount!)}),
      action: t('Save'),
    );
    if (!ok || !mounted) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final message = await ServicesScope.of(context).backOffice.editLoan(
        l.id,
        amount: amount,
        productId: _productId == l.productId ? 0 : _productId,
        reason: _reason.text,
        note: _note.text,
      );
      if (mounted) Navigator.pop(context, message);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(context, e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.loan;
    final inList = l.products.any((p) => p.id == l.productId);
    return Scaffold(
      appBar: AppBar(title: Text(t('Edit loan #{id}', {'id': l.id})), actions: const [SpeakerButton(intro: 'bo_edit')]),
      body: ListView(
        key: const Key('edit-form'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          Text(l.borrower, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          Text([clientTypeLabel(l.clientType, l.loanPurpose), l.phone].where((s) => s.isNotEmpty).join(' · '), style: const TextStyle(color: Brand.muted)),
          const SizedBox(height: 12),
          BoFacts([
            (t('Status'), _statusLabel(l.status)),
            (t('Amount now'), ugx(l.amount)),
            (t('Amount asked for'), l.requestedAmount != l.amount ? ugx(l.requestedAmount) : ''),
            (t('Loan'), [l.product, l.term].where((s) => s.isNotEmpty).join(' · ')),
            (t('Applied'), l.appliedOn),
          ]),
          if (l.makesOffer) ...[
            const SizedBox(height: 8),
            MessageBox(
              kind: MessageKind.info,
              text: t('If you change the amount or the loan, the client gets a new offer to accept or reject before it is paid out.'),
            ),
          ],
          const SectionTitle('Changes'),
          TextField(
            key: const Key('edit-amount'),
            controller: _amount,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: t('Amount (UGX)'), prefixIcon: const Icon(Icons.payments_outlined)),
          ),
          if (l.products.isNotEmpty) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              key: const Key('edit-product'),
              initialValue: _productId,
              isExpanded: true,
              decoration: InputDecoration(labelText: t('Loan')),
              items: [
                if (!inList) DropdownMenuItem(value: l.productId, child: Text(l.product.isNotEmpty ? l.product : t('Keep the present terms'))),
                for (final p in l.products)
                  DropdownMenuItem(value: p.id, child: Text('${p.name} · ${p.term}', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: _sending ? null : (v) => setState(() => _productId = v ?? _productId),
            ),
          ],
          const SizedBox(height: 12),
          TextField(controller: _reason, maxLines: 3, decoration: InputDecoration(labelText: t('Reason for the loan'))),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLines: 2,
            decoration: InputDecoration(labelText: t('Why it changed (optional, sent to the client with a new offer)')),
          ),
          if (_error != null) ...[const SizedBox(height: 12), MessageBox(text: _error!)],
          const SizedBox(height: 16),
          BoSendButton(key: const Key('edit-save'), label: t('Save changes'), icon: Icons.save_outlined, sending: _sending, onPressed: _save),
        ],
      ),
    );
  }
}
