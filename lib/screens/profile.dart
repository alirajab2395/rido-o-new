import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'help.dart';
import 'welcome.dart';

String _formatDate(DateTime date) {
  return '${date.day}/${date.month}/${date.year}';
}

/// Rider profile: editable name, gender and emergency contact,
/// plus ride stats, language preference, logout and delete account.
class RiderProfileScreen extends StatefulWidget {
  const RiderProfileScreen({super.key});

  @override
  State<RiderProfileScreen> createState() => _RiderProfileScreenState();
}

class _RiderProfileScreenState extends State<RiderProfileScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emergencyNameController =
      TextEditingController();
  final TextEditingController _emergencyPhoneController =
      TextEditingController();

  String _gender = 'Male';
  String _language = 'en';
  bool _saving = false;

  Stream<List<Ride>>? _ridesStream;

  @override
  void initState() {
    super.initState();
    final user = appState.user;
    if (user != null) {
      _nameController.text = user.name;
      _emergencyNameController.text = user.emergencyContactName;
      _emergencyPhoneController.text = user.emergencyContactPhone;
      _gender = user.gender.isEmpty ? 'Male' : user.gender;
      _language = user.language;
      _ridesStream = appState.firebase.ridesForUser(
        uid: user.uid,
        asDriver: appState.role == 'driver',
      );
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emergencyNameController.dispose();
    _emergencyPhoneController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final user = appState.user;
    if (user == null) {
      showError(context, 'You are not signed in.');
      return;
    }
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      showError(context, 'Please enter your name.');
      return;
    }
    setState(() => _saving = true);
    try {
      final updated = AppUser(
        uid: user.uid,
        role: user.role,
        roles: user.roles,
        phone: user.phone,
        name: name,
        surname: user.surname,
        email: user.email,
        gender: _gender,
        photoUrl: user.photoUrl,
        // NOTE: the language choice is saved to the user document,
        // but the UI stays English in v1 — full Urdu strings are a
        // follow-up.
        language: _language,
        emergencyContactName: _emergencyNameController.text.trim(),
        emergencyContactPhone: _emergencyPhoneController.text.trim(),
        status: user.status,
        pin: user.pin,
        createdAt: user.createdAt,
      );
      await appState.firebase.saveUser(updated);
      appState.user = updated;
      if (!mounted) return;
      showMessage(context, 'Profile saved.');
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _logout() async {
    try {
      await appState.firebase.signOut();
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
      return;
    }
    await appState.clearSession();
    if (!mounted) return;
    await Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const WelcomeScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = appState.user;
    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: const EmptyState(message: 'You are not signed in.'),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InfoRow(label: 'Phone', value: user.phone),
                    if (appState.role == 'driver')
                      InfoRow(
                        label: 'Account status',
                        value: switch (appState.driver?.status) {
                          'approved' => 'Approved',
                          'rejected' => 'Rejected',
                          'suspended' => 'Suspended',
                          _ => 'Approval Pending',
                        },
                        valueColor:
                            appState.driver?.status == 'approved'
                                ? AppColors.green
                                : AppColors.yellow,
                      ),
                    if (_ridesStream != null)
                      StreamBuilder<List<Ride>>(
                        stream: _ridesStream,
                        builder: (context, snapshot) {
                          final count = snapshot.data?.length;
                          return InfoRow(
                            label: 'Total rides',
                            value: count == null ? '…' : '$count',
                          );
                        },
                      ),
                    InfoRow(
                      label: 'Member since',
                      value: user.createdAt == null
                          ? '—'
                          : _formatDate(user.createdAt!),
                    ),
                  ],
                ),
              ),
            ),
            const SectionHeader(title: 'Your details'),
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _gender,
              decoration: const InputDecoration(labelText: 'Gender'),
              items: const [
                DropdownMenuItem(value: 'Male', child: Text('Male')),
                DropdownMenuItem(value: 'Female', child: Text('Female')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _gender = value);
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _language,
              decoration: const InputDecoration(labelText: 'Language'),
              items: const [
                DropdownMenuItem(value: 'en', child: Text('English')),
                DropdownMenuItem(value: 'ur', child: Text('Urdu')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _language = value);
              },
            ),
            const SectionHeader(title: 'Emergency contact'),
            TextField(
              controller: _emergencyNameController,
              decoration:
                  const InputDecoration(labelText: 'Contact name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _emergencyPhoneController,
              decoration:
                  const InputDecoration(labelText: 'Contact phone'),
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 24),
            YellowButton(
              label: _saving ? 'Saving…' : 'Save profile',
              onPressed: _saving ? null : _save,
            ),
            const SizedBox(height: 24),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.privacy_tip,
                color: AppColors.yellow,
              ),
              title: const Text('Privacy & Delete Account', style: AppText.body),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const PrivacyScreen(),
                  ),
                );
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.logout, color: AppColors.red),
              title: const Text(
                'Logout',
                style: TextStyle(color: AppColors.red, fontSize: 16),
              ),
              onTap: _logout,
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

/// Notifications for the signed-in user, filterable by type.
/// Items come from Firestore; nothing is seeded.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String _filter = 'All';
  Stream<List<Map<String, dynamic>>>? _notificationsStream;

  static const _filters = ['All', 'Rides', 'Payments', 'Promos'];

  @override
  void initState() {
    super.initState();
    final uid = appState.user?.uid;
    if (uid != null) {
      _notificationsStream = appState.firebase.notificationsStream(uid);
    }
  }

  bool _matchesFilter(Map<String, dynamic> item) {
    if (_filter == 'All') return true;
    final type = (item['type']?.toString() ?? '').toLowerCase();
    switch (_filter) {
      case 'Rides':
        return type.contains('ride');
      case 'Payments':
        return type.contains('payment');
      case 'Promos':
        return type.contains('promo');
      default:
        return true;
    }
  }

  String _timeText(Map<String, dynamic> item) {
    final raw = item['createdAt'];
    if (raw == null) return '';
    try {
      final date = (raw as dynamic).toDate() as DateTime;
      return _formatDate(date);
    } catch (_) {
      return raw.toString();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_notificationsStream == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Notifications')),
        body: const EmptyState(message: 'You are not signed in.'),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 8,
              children: _filters
                  .map(
                    (filter) => ChoiceChip(
                      label: Text(filter),
                      selected: _filter == filter,
                      selectedColor: AppColors.yellow,
                      labelStyle: TextStyle(
                        color: _filter == filter
                            ? AppColors.black
                            : AppColors.text,
                        fontWeight: FontWeight.bold,
                      ),
                      backgroundColor: AppColors.surface,
                      onSelected: (_) =>
                          setState(() => _filter = filter),
                    ),
                  )
                  .toList(),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _notificationsStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        snapshot.error.toString(),
                        style: AppText.subtitle,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const LoadingView();
                }
                final items = (snapshot.data ?? [])
                    .where(_matchesFilter)
                    .toList();
                if (items.isEmpty) {
                  return const EmptyState(message: 'No notifications yet.');
                }
                return ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final item = items[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        title: Text(
                          item['title']?.toString() ?? '',
                          style: AppText.body,
                        ),
                        subtitle: Text(
                          item['body']?.toString() ?? '',
                          style: AppText.subtitle,
                        ),
                        trailing: Text(
                          _timeText(item),
                          style: AppText.subtitle,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
