import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Admin driver review: Pending / Approved / Suspended / Rejected.
/// Tap a driver to see their documents and correct their vehicle
/// category or gender (admin correction only), then approve,
/// reject, suspend or reinstate.
class AdminDriversScreen extends StatelessWidget {
  const AdminDriversScreen({super.key});

  static const _tabs = [
    ('pending', 'Pending'),
    ('approved', 'Approved'),
    ('suspended', 'Suspended'),
    ('rejected', 'Rejected'),
  ];

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: _tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Drivers'),
          bottom: TabBar(
            tabs: _tabs.map((t) => Tab(text: t.$2)).toList(),
            labelColor: AppColors.yellow,
            unselectedLabelColor: AppColors.muted,
            indicatorColor: AppColors.yellow,
          ),
        ),
        body: TabBarView(
          children:
              _tabs.map((t) => _DriverTab(status: t.$1)).toList(),
        ),
      ),
    );
  }
}

class _DriverTab extends StatefulWidget {
  final String status;

  const _DriverTab({required this.status});

  @override
  State<_DriverTab> createState() => _DriverTabState();
}

class _DriverTabState extends State<_DriverTab> {
  Future<List<DriverProfile>>? _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _future = appState.firebase.fetchDriversByStatus(widget.status);
    });
  }

  Future<String?> _reasonDialog(String title) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Reason (required)',
          ),
          maxLines: 3,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _showDetail(DriverProfile driver) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) =>
          _DriverDetailDialog(driver: driver, reasonDialog: _reasonDialog),
    );
    if (changed == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<DriverProfile>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingView();
        }
        if (snapshot.hasError) {
          return EmptyState(
            message: 'Could not load drivers: ${snapshot.error}',
          );
        }
        final drivers = snapshot.data ?? [];
        if (drivers.isEmpty) {
          return EmptyState(
            message: 'No ${widget.status} drivers.',
          );
        }
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView.builder(
            itemCount: drivers.length,
            itemBuilder: (context, i) {
              final driver = drivers[i];
              return Card(
                margin: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: ListTile(
                  title: FutureBuilder<AppUser?>(
                    future: appState.firebase.fetchUser(driver.uid),
                    builder: (context, userSnapshot) {
                      final user = userSnapshot.data;
                      final name = user != null && user.name.isNotEmpty
                          ? user.name
                          : 'Driver ${driver.uid.length > 6 ? driver.uid.substring(0, 6) : driver.uid}';
                      return Text(name, style: AppText.label);
                    },
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FutureBuilder<AppUser?>(
                        future: appState.firebase.fetchUser(driver.uid),
                        builder: (context, userSnapshot) {
                          final phone = userSnapshot.data?.phone ?? '';
                          return Text(
                            phone.isEmpty ? driver.uid : phone,
                            style: AppText.subtitle,
                          );
                        },
                      ),
                      Text(
                        '${driver.make} ${driver.model} • ${driver.plate}',
                        style: AppText.subtitle,
                      ),
                      Row(
                        children: [
                          StarsDisplay(rating: driver.rating),
                          const SizedBox(width: 8),
                          Text(
                            '${driver.totalRides} rides',
                            style: AppText.subtitle,
                          ),
                        ],
                      ),
                    ],
                  ),
                  trailing: const Icon(
                    Icons.chevron_right,
                    color: AppColors.yellow,
                  ),
                  onTap: () => _showDetail(driver),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _DriverDetailDialog extends StatefulWidget {
  final DriverProfile driver;
  final Future<String?> Function(String title) reasonDialog;

  const _DriverDetailDialog({
    required this.driver,
    required this.reasonDialog,
  });

  @override
  State<_DriverDetailDialog> createState() => _DriverDetailDialogState();
}

class _DriverDetailDialogState extends State<_DriverDetailDialog> {
  late VehicleType _vehicleType;
  late String _gender;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _vehicleType = widget.driver.vehicleType;
    _gender = widget.driver.gender.isEmpty ? 'Male' : widget.driver.gender;
  }

  String? get _adminId {
    final uid = appState.user?.uid;
    if (uid == null) {
      showError(context, 'Admin session missing — please log in again.');
      return null;
    }
    return uid;
  }

  Future<void> _saveCorrections() async {
    try {
      await appState.firebase.saveDriver(
        widget.driver.copyWith(vehicleType: _vehicleType, gender: _gender),
      );
      if (!mounted) return;
      showMessage(context, 'Driver details updated.');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _setStatus(String status) async {
    final adminId = _adminId;
    if (adminId == null) return;
    String? reason;
    if (status == 'rejected') {
      reason = await widget.reasonDialog('Reject driver');
      if (reason == null || reason.isEmpty) {
        if (mounted) showError(context, 'A reason is required.');
        return;
      }
    }
    try {
      await appState.firebase.setDriverStatus(
        widget.driver.uid,
        status,
        reason: reason,
        adminId: adminId,
      );
      if (!mounted) return;
      showMessage(context, 'Driver $status.');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _enlargeImage(String url) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        child: InteractiveViewer(
          child: Image.network(
            url,
            errorBuilder: (context, error, stackTrace) =>
                const EmptyState(message: 'Image unavailable.'),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final driver = widget.driver;
    final documents = driver.documents.entries.toList();
    return AlertDialog(
      title: Text('${driver.make} ${driver.model} • ${driver.plate}'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            InfoRow(label: 'Driver id', value: driver.uid),
            InfoRow(label: 'Status', value: driver.status),
            InfoRow(
              label: 'Rating',
              value:
                  '${driver.rating.toStringAsFixed(1)} (${driver.ratingCount} ratings)',
            ),
            InfoRow(label: 'Total rides', value: '${driver.totalRides}'),
            if (driver.rejectReason != null &&
                driver.rejectReason!.isNotEmpty)
              InfoRow(label: 'Reject reason', value: driver.rejectReason!),
            const SizedBox(height: 16),
            const Text('Documents', style: AppText.label),
            const SizedBox(height: 8),
            if (documents.isEmpty)
              const EmptyState(message: 'No documents uploaded.')
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: documents.map((entry) {
                  return InkWell(
                    onTap: () => _enlargeImage(entry.value),
                    child: Column(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            entry.value,
                            width: 100,
                            height: 100,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                Container(
                              width: 100,
                              height: 100,
                              color: AppColors.surface2,
                              alignment: Alignment.center,
                              child: const Text(
                                'Unavailable',
                                style: AppText.subtitle,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(entry.key, style: AppText.subtitle),
                      ],
                    ),
                  );
                }).toList(),
              ),
            const SizedBox(height: 16),
            const Text('Vehicle category', style: AppText.label),
            DropdownButton<VehicleType>(
              value: _vehicleType,
              isExpanded: true,
              items: VehicleType.values
                  .map(
                    (t) => DropdownMenuItem(value: t, child: Text(t.label)),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _vehicleType = value);
              },
            ),
            const SizedBox(height: 8),
            const Text('Gender', style: AppText.label),
            DropdownButton<String>(
              value: _gender,
              isExpanded: true,
              items: const [
                DropdownMenuItem(value: 'Male', child: Text('Male')),
                DropdownMenuItem(value: 'Female', child: Text('Female')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _gender = value);
              },
            ),
            const Text(
              'Admin correction only',
              style: AppText.subtitle,
            ),
            const SizedBox(height: 12),
            YellowButton(
              label: 'Save corrections',
              outline: true,
              onPressed: _busy ? null : _saveCorrections,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Close'),
        ),
        if (driver.status == 'pending' || driver.status == 'rejected')
          TextButton(
            onPressed: _busy ? null : () => _setStatus('approved'),
            child: const Text('Approve'),
          ),
        if (driver.status == 'pending')
          TextButton(
            onPressed: _busy ? null : () => _setStatus('rejected'),
            child: const Text('Reject'),
          ),
        if (driver.status == 'approved')
          TextButton(
            onPressed: _busy ? null : () => _setStatus('suspended'),
            child: const Text('Suspend'),
          ),
        if (driver.status == 'suspended')
          TextButton(
            onPressed: _busy ? null : () => _setStatus('approved'),
            child: const Text('Reinstate'),
          ),
      ],
    );
  }
}
