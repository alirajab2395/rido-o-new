import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'welcome.dart';

/// Help & support: real support numbers from admin settings,
/// and the FAQ. No promo-code questions, no "24/7" claims.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  static const _faqs = [
    (
      question: 'How do I pay for a ride?',
      answer:
          'Cash payment only. Pay the agreed fare in cash to the driver when the ride ends.',
    ),
    (
      question: 'Is cancelling a ride free?',
      answer:
          'Yes, cancel is free. You can cancel before the driver arrives at no charge.',
    ),
    (
      question: 'What is a women-only ride?',
      answer:
          'Female passengers can turn on women-only rides. Only female drivers will see the request, and if none is nearby you can choose to also show male drivers.',
    ),
    (
      question: 'What are the support hours?',
      answer:
          'Support hours are 8am to 10pm. Call or WhatsApp us during those hours.',
    ),
  ];

  String _digits(String phone) => phone.replaceAll(RegExp(r'[^0-9]'), '');

  Future<void> _call(BuildContext context, String phone) async {
    try {
      final ok = await launchUrl(Uri.parse('tel:$phone'));
      if (!ok && context.mounted) {
        showError(context, 'Could not open the phone app.');
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _whatsApp(BuildContext context, String phone) async {
    try {
      final ok = await launchUrl(
        Uri.parse('https://wa.me/${_digits(phone)}'),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && context.mounted) {
        showError(context, 'Could not open WhatsApp.');
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final supportPhone = appState.settings.supportPhone.trim();
    final supportWhatsapp = appState.settings.supportWhatsapp.trim();
    return Scaffold(
      appBar: AppBar(title: const Text('Help & support')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHeader(
              title: 'Contact support',
              subtitle: 'Support hours are 8am to 10pm.',
            ),
            if (supportPhone.isNotEmpty)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.call, color: AppColors.yellow),
                  title: const Text('Call support', style: AppText.body),
                  subtitle: Text(supportPhone, style: AppText.subtitle),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _call(context, supportPhone),
                ),
              ),
            if (supportWhatsapp.isNotEmpty)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.chat, color: AppColors.yellow),
                  title:
                      const Text('WhatsApp support', style: AppText.body),
                  subtitle:
                      Text(supportWhatsapp, style: AppText.subtitle),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _whatsApp(context, supportWhatsapp),
                ),
              ),
            if (supportPhone.isEmpty && supportWhatsapp.isEmpty)
              const EmptyState(
                message: 'No support number has been set yet.',
              ),
            const SectionHeader(title: 'Frequently asked questions'),
            ..._faqs.map(
              (faq) => Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ExpansionTile(
                  title: Text(faq.question, style: AppText.body),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Text(faq.answer, style: AppText.subtitle),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Privacy Policy + Terms of Service, and account deletion.
/// Deletion marks the account deleted and removes the Firebase
/// Auth user (see FirebaseService.deleteAccount).
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  Future<void> _deleteAccount(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text(
          'Your account will be deleted. Your profile and login will '
          'be removed. Your ride history is kept for record-keeping. '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep my account'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'Delete my account',
              style: TextStyle(color: AppColors.red),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await appState.firebase.deleteAccount();
    } catch (e) {
      if (context.mounted) showError(context, e);
      return;
    }
    await appState.clearSession();
    if (!context.mounted) return;
    await Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const WelcomeScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy & Terms')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHeader(title: 'Privacy Policy'),
            const Text(
              'Rido-O collects only what is needed to run the ride '
              'service: your name, phone number, gender, emergency '
              'contact, ride pickups and drop-offs, and your driver '
              'ratings. Your live location is used only while booking '
              'and during a ride, and is shared only with your driver '
              'and, if you use SOS, with your emergency contact. We do '
              'not sell your data. Payment is cash, so we do not store '
              'any card or bank details for passengers. You can ask support '
              'to correct your details, and you can delete your account '
              'below at any time.',
              style: AppText.body,
            ),
            const SectionHeader(title: 'Terms of Service'),
            const Text(
              'Rido-O connects passengers with independent drivers in '
              'Chakwal district. Fares are agreed before the ride and '
              'paid in cash to the driver. Cancelling a ride is free. '
              'Passengers and drivers must treat each other with respect; '
              'abuse, harassment or unsafe behaviour can lead to the '
              'account being blocked. Rido-O is not responsible for '
              'items left in a vehicle — contact the driver or support '
              'as soon as possible. These terms may be updated by the '
              'admin, and continued use of the app means you accept '
              'the current version.',
              style: AppText.body,
            ),
            const SizedBox(height: 32),
            YellowButton(
              label: 'Delete Account',
              onPressed: () => _deleteAccount(context),
              outline: true,
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
