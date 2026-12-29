import 'package:flutter/material.dart';

import '../ui/account_actions.dart';
import '../audio/speaker_button.dart';
import '../api/api_client.dart';
import '../auth/user.dart';
import '../l10n/l10n.dart';
import '../staff/models.dart' show ugx;
import '../theme.dart';
import '../ui/brand.dart';
import '../ui/common.dart';
import 'client_home.dart' show ClientData;
import 'models.dart';
import 'profile_screen.dart';

/// The member's profile (activity_client_profile): read-only sections, as in
/// the existing app. Contact details and next of kin can be changed with
/// Edit; the rest is kept by the Nsimbi office.
class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key, required this.user, required this.data});
  final AppUser user;
  final ClientData data;

  Widget _section(String title, IconData icon, List<Widget> rows) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconCircle(icon, size: 36),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ...rows,
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: data,
      builder: (context, _) {
        final c = data.client;
        final name = c == null
            ? user.displayName
            : '${asString(c['fname'])} ${asString(c['lname'])}'.trim();
        final initials = name
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .take(2)
            .map((w) => w[0].toUpperCase())
            .join();
        return Scaffold(
          appBar: AppBar(
            leading: const BackButton(),
            title: Text(t('Profile')),
            actions: [
              // Staff details are kept by the office.
              if (c != null && !isStaffBorrower(c))
                TextButton.icon(
                  key: const Key('action-profile'),
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: () async {
                    final saved = await Navigator.of(context).push<bool>(
                      MaterialPageRoute(
                        builder: (_) => ProfileScreen(client: c),
                      ),
                    );
                    if (saved == true && context.mounted) {
                      await data.load(context);
                    }
                  },
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(t('Edit')),
                ),
              const SpeakerButton.tab(intro: 'profile'),
              const LogoutAction(),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () => data.load(context),
            child: ListView(
              key: const Key('profile-tab-list'),
              padding: const EdgeInsets.all(16),
              children: [
                if (data.error != null) ...[
                  MessageBox(
                    text: data.error!,
                    action: TextButton(
                      onPressed: () => data.load(context),
                      child: Text(t('Retry')),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (data.noProfile)
                  MessageBox(
                    kind: MessageKind.info,
                    text: t(
                      'Your member details are not available in the app yet. Please contact the Nsimbi office.',
                    ),
                  ),
                if (c == null && data.loading) const Loading(),
                if (c != null) ...[
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: brandGradient,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 32,
                          backgroundColor: Brand.green,
                          child: Text(
                            initials,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                key: const Key('profile-name'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (asString(c['username']).isNotEmpty)
                                Text(
                                  '@${asString(c['username'])}',
                                  style: const TextStyle(
                                    color: Brand.onBlueMuted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _section(t('Personal Information'), Icons.person_outline, [
                    FieldRow(t('Phone number'), asString(c['phone'])),
                    FieldRow(t('Email'), asString(c['emails'] ?? c['email'])),
                    FieldRow(t('Gender'), asString(c['gender'])),
                    FieldRow(t('Date of birth'), asString(c['dob'])),
                    FieldRow('NIN', asString(c['nin'])),
                    if (!isStaffBorrower(c)) FieldRow(t('District'), asString(c['district'])),
                    FieldRow(t('Location / village'), asString(c['location'])),
                  ]),
                  _section(
                    t('Business Information'),
                    Icons.storefront_outlined,
                    [
                      FieldRow(t('Business'), asString(c['business_name'])),
                      FieldRow(
                        t('Business type'),
                        asString(c['business_type']),
                      ),
                      FieldRow(
                        t('Business period'),
                        asString(c['business_period']),
                      ),
                    ],
                  ),
                  _section(
                    t('Banking Details'),
                    Icons.account_balance_outlined,
                    [
                      FieldRow(t('Bank'), asString(c['bank_name'])),
                      FieldRow(
                        t('Account number'),
                        asString(c['bank_account']),
                      ),
                    ],
                  ),
                  if (!isStaffBorrower(c))
                  _section(t('Next of Kin'), Icons.family_restroom, [
                    FieldRow(t('Name'), asString(c['nok_name'])),
                    FieldRow(t('Phone number'), asString(c['nok_tel'])),
                    FieldRow(t('Relationship'), asString(c['nok_rel'])),
                  ]),
                  _section(t('Loan Summary'), Icons.payments_outlined, [
                    FieldRow(
                      t('Loan status'),
                      LoanStatus.label(
                        asString(c['loan_status']).toUpperCase(),
                      ),
                    ),
                    if (LoanStatus.canPay(
                      asString(c['loan_status']).toUpperCase(),
                      asInt(c['loan_balance']),
                    ))
                      FieldRow(
                        t('Loan balance'),
                        ugx(asInt(c['loan_balance'])),
                      ),
                  ]),
                  Text(
                    isStaffBorrower(c)
                        ? t('To change your details, contact the Nsimbi office.')
                        : t(
                            'To change your name, NIN, business or bank details, contact your loan officer or the Nsimbi office.',
                          ),
                    style: const TextStyle(color: Brand.muted),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
