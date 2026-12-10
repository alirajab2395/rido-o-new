import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/location_service.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_complaints.dart';
import 'admin_drivers.dart';
import 'admin_rides.dart';
import 'admin_settings.dart';
import 'admin_login.dart';

/// Admin home: live stats, a 7-day rides chart and recent rides,
/// all computed from Firestore — nothing is hardcoded. Tiles lead
/// to the admin sections; the deposit, withdrawal, SOS and wallet
/// review views live in this file.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  bool _loading = true;
  List<Ride> _rides = [];
  List<DriverProfile> _approvedDrivers = [];
  List<Complaint> _complaints = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rides = await appState.firebase.fetchAllRides();
      final drivers =
          await appState.firebase.fetchDriversByStatus('approved');
      final complaints = await appState.firebase.fetchComplaints();
      if (!mounted) return;
      setState(() {
        _rides = rides;
        _approvedDrivers = drivers;
        _complaints = complaints;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      showError(context, e);
    }
  }

  Future<void> _logout() async {
    try {
      await appState.firebase.signOut();
    } catch (e) {
      if (mounted) showError(context, e);
    }
    await appState.clearSession();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const AdminLoginScreen()),
    );
  }

  String _dateLabel(DateTime d) => '${d.day}/${d.month}/${d.year}';

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final total = _rides.length;
    final completed =
        _rides.where((r) => r.state == 'completed').toList();
    final totalCommission =
        completed.fold<int>(0, (sum, r) => sum + r.commission);
    final completionRate =
        total == 0 ? 0.0 : completed.length / total * 100;
    final onlineDrivers =
        _approvedDrivers.where((d) => d.isOnline).length;
    final openComplaints =
        _complaints.where((c) => c.status == 'Open').length;

    // Live map data: online drivers with a known position, and
    // rides that are currently in progress.
    final onlineDriversWithLocation = _approvedDrivers
        .where((d) => d.isOnline && d.lat != null && d.lng != null)
        .toList();
    const activeStates = [
      'accepted',
      'driver_en_route',
      'arrived',
      'in_progress',
    ];
    final activeRides =
        _rides.where((r) => activeStates.contains(r.state)).toList();
    final liveMarkers = <MapMarker>[
      for (final d in onlineDriversWithLocation)
        MapMarker(
          point: LatLng(d.lat!, d.lng!),
          title: 'Driver — ${d.make} ${d.model} • ${d.plate}',
          color: AppColors.yellow,
        ),
      for (final r in activeRides) ...[
        MapMarker(
          point: LatLng(r.pickup.lat, r.pickup.lng),
          title: 'Pickup — ${r.pickup.address}',
          color: AppColors.green,
        ),
        MapMarker(
          point: LatLng(r.drop.lat, r.drop.lng),
          title: 'Drop-off — ${r.drop.address}',
          color: AppColors.red,
        ),
      ],
    ];
    final liveCenter = liveMarkers.isEmpty
        ? LocationService.chakwalCenter
        : liveMarkers.first.point;

    // Rides per day for the last 7 days, from the real rides list.
    final now = DateTime.now();
    final days = List.generate(
      7,
      (i) => DateTime(now.year, now.month, now.day)
          .subtract(Duration(days: 6 - i)),
    );
    final counts = days
        .map((d) => _rides
            .where((r) =>
                r.createdAt != null && _sameDay(r.createdAt!, d))
            .length)
        .toList();
    final maxCount = counts.fold<int>(0, (m, c) => c > m ? c : m);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _load,
            tooltip: 'Refresh',
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _logout,
            tooltip: 'Log out',
          ),
        ],
      ),
      body: _loading
          ? const LoadingView()
          : RefreshIndicator(
              onRefresh: _load,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SectionHeader(title: 'Overview'),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _statCard('Total rides', '$total'),
                        _statCard('Completed', '${completed.length}'),
                        _statCard(
                          'Completion rate',
                          '${completionRate.toStringAsFixed(0)}%',
                        ),
                        _statCard(
                          'Total commission',
                          'Rs $totalCommission',
                        ),
                        _statCard(
                          'Approved drivers',
                          '${_approvedDrivers.length}',
                        ),
                        _statCard('Drivers online', '$onlineDrivers'),
                        _statCard('Open complaints', '$openComplaints'),
                      ],
                    ),
                    const SectionHeader(
                      title: 'Live Map',
                      subtitle: 'Online drivers and active rides.',
                    ),
                    RealMap(
                      center: liveCenter,
                      markers: liveMarkers,
                      height: 260,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${onlineDriversWithLocation.length} driver(s) '
                      'online • ${activeRides.length} active ride(s)',
                      style: AppText.subtitle,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _legendDot(AppColors.yellow, 'Online driver'),
                        const SizedBox(width: 16),
                        _legendDot(AppColors.green, 'Pickup'),
                        const SizedBox(width: 16),
                        _legendDot(AppColors.red, 'Drop-off'),
                      ],
                    ),
                    const SectionHeader(
                      title: 'Rides — last 7 days',
                      subtitle: 'One bar per day, from real ride records.',
                    ),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: counts.every((c) => c == 0)
                          ? const EmptyState(
                              message: 'No rides in the last 7 days.',
                            )
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: List.generate(7, (i) {
                                final height = maxCount == 0
                                    ? 4.0
                                    : 8.0 +
                                        (counts[i] / maxCount) * 92.0;
                                return Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${counts[i]}',
                                        style: AppText.label,
                                      ),
                                      const SizedBox(height: 4),
                                      Container(
                                        height: height,
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.yellow,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        '${days[i].day}/${days[i].month}',
                                        style: AppText.subtitle.copyWith(
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ),
                    ),
                    const SectionHeader(title: 'Recent rides'),
                    if (_rides.isEmpty)
                      const EmptyState(message: 'No rides yet.')
                    else
                      ..._rides.take(10).map((ride) => Card(
                            child: ListTile(
                              title: Text(
                                '${ride.pickup.address} → ${ride.drop.address}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${ride.driverName} • ${ride.state}'
                                '${ride.createdAt == null ? '' : ' • ${_dateLabel(ride.createdAt!)}'}',
                              ),
                              trailing: Text(
                                'Rs ${ride.agreedFare}',
                                style: AppText.label,
                              ),
                            ),
                          )),
                    const SectionHeader(title: 'Manage'),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _tile(context, 'Drivers', const AdminDriversScreen()),
                        _tile(context, 'Rides', const AdminRidesScreen()),
                        _tile(
                          context,
                          'Complaints',
                          const AdminComplaintsScreen(),
                        ),
                        _tile(
                          context,
                          'Settings',
                          const AdminSettingsScreen(),
                        ),
                        _tile(
                          context,
                          'Deposits',
                          const DepositReviewView(),
                        ),
                        _tile(
                          context,
                          'Withdrawals',
                          const WithdrawalReviewView(),
                        ),
                        _tile(context, 'SOS alerts', const SosAlertsView()),
                        _tile(
                          context,
                          'Wallet adjust',
                          const WalletAdjustView(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    YellowButton(
                      label: 'Log out',
                      outline: true,
                      onPressed: _logout,
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _statCard(String label, String value) {
    return Container(
      width: 160,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: AppText.price.copyWith(fontSize: 22)),
          const SizedBox(height: 4),
          Text(label, style: AppText.subtitle),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: AppText.subtitle),
      ],
    );
  }

  Widget _tile(BuildContext context, String label, Widget screen) {
    return SizedBox(
      width: 160,
      child: YellowButton(
        label: label,
        outline: true,
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => screen),
          );
        },
      ),
    );
  }
}

String? _adminId(BuildContext context) {
  final uid = appState.user?.uid;
  if (uid == null) {
    showError(context, 'Admin session missing — please log in again.');
    return null;
  }
  return uid;
}

Future<String?> _reasonDialog(
  BuildContext context, {
  required String title,
  required String label,
}) async {
  final controller = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        decoration: InputDecoration(labelText: label),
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

// ------------------------------------------------------------------
// Deposit review.
// ------------------------------------------------------------------

class DepositReviewView extends StatefulWidget {
  const DepositReviewView({super.key});

  @override
  State<DepositReviewView> createState() => _DepositReviewViewState();
}

class _DepositReviewViewState extends State<DepositReviewView> {
  Future<List<DepositRequest>>? _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _future = appState.firebase.fetchDeposits();
    });
  }

  Future<void> _setStatus(DepositRequest deposit, String status) async {
    final adminId = _adminId(context);
    if (adminId == null) return;
    String? reason;
    if (status == 'rejected') {
      reason = await _reasonDialog(
        context,
        title: 'Reject deposit',
        label: 'Reason (required)',
      );
      if (reason == null || reason.isEmpty) {
        if (mounted) showError(context, 'A reason is required.');
        return;
      }
    }
    try {
      await appState.firebase.setDepositStatus(
        deposit.id,
        status,
        reason: reason,
        adminId: adminId,
      );
      if (!mounted) return;
      showMessage(context, 'Deposit $status.');
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Deposit requests')),
      body: FutureBuilder<List<DepositRequest>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return EmptyState(message: 'Could not load deposits: ${snapshot.error}');
          }
          final deposits = snapshot.data ?? [];
          if (deposits.isEmpty) {
            return const EmptyState(message: 'No deposit requests.');
          }
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.builder(
              itemCount: deposits.length,
              itemBuilder: (context, i) {
                final deposit = deposits[i];
                return Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InfoRow(label: 'Driver', value: deposit.driverId),
                        InfoRow(
                          label: 'Amount',
                          value: 'Rs ${deposit.amount}',
                        ),
                        InfoRow(label: 'Status', value: deposit.status),
                        if (deposit.slipUrl.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(
                              deposit.slipUrl,
                              height: 180,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  const EmptyState(
                                message: 'Slip image unavailable.',
                              ),
                            ),
                          ),
                        ],
                        if (deposit.status == 'pending') ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: YellowButton(
                                  label: 'Approve',
                                  onPressed: () =>
                                      _setStatus(deposit, 'approved'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: YellowButton(
                                  label: 'Reject',
                                  outline: true,
                                  onPressed: () =>
                                      _setStatus(deposit, 'rejected'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------------
// Withdrawal review.
// ------------------------------------------------------------------

class WithdrawalReviewView extends StatefulWidget {
  const WithdrawalReviewView({super.key});

  @override
  State<WithdrawalReviewView> createState() => _WithdrawalReviewViewState();
}

class _WithdrawalReviewViewState extends State<WithdrawalReviewView> {
  Future<List<WithdrawalRequest>>? _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _future = appState.firebase.fetchWithdrawals();
    });
  }

  Future<void> _markPaid(WithdrawalRequest withdrawal) async {
    final adminId = _adminId(context);
    if (adminId == null) return;
    final controller = TextEditingController();
    final ref = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Mark paid'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Payment reference',
          ),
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
    if (ref == null || ref.isEmpty) {
      if (mounted) showError(context, 'A payment reference is required.');
      return;
    }
    try {
      await appState.firebase.setWithdrawalStatus(
        withdrawal.id,
        'paid',
        paidRef: ref,
        adminId: adminId,
      );
      if (!mounted) return;
      showMessage(context, 'Withdrawal marked paid.');
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _reject(WithdrawalRequest withdrawal) async {
    final adminId = _adminId(context);
    if (adminId == null) return;
    final reason = await _reasonDialog(
      context,
      title: 'Reject withdrawal',
      label: 'Reason (required)',
    );
    if (reason == null || reason.isEmpty) {
      if (mounted) showError(context, 'A reason is required.');
      return;
    }
    try {
      await appState.firebase.setWithdrawalStatus(
        withdrawal.id,
        'rejected',
        reason: reason,
        adminId: adminId,
      );
      if (!mounted) return;
      showMessage(context, 'Withdrawal rejected.');
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Withdrawal requests')),
      body: FutureBuilder<List<WithdrawalRequest>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return EmptyState(
              message: 'Could not load withdrawals: ${snapshot.error}',
            );
          }
          final withdrawals = snapshot.data ?? [];
          if (withdrawals.isEmpty) {
            return const EmptyState(message: 'No withdrawal requests.');
          }
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.builder(
              itemCount: withdrawals.length,
              itemBuilder: (context, i) {
                final w = withdrawals[i];
                return Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InfoRow(label: 'Driver', value: w.driverId),
                        InfoRow(label: 'Amount', value: 'Rs ${w.amount}'),
                        InfoRow(label: 'Bank', value: w.bank),
                        InfoRow(label: 'Account name', value: w.accountName),
                        InfoRow(
                          label: 'Account no.',
                          value: w.accountNumber,
                        ),
                        InfoRow(label: 'Status', value: w.status),
                        if (w.paidRef != null && w.paidRef!.isNotEmpty)
                          InfoRow(label: 'Paid ref', value: w.paidRef!),
                        if (w.status == 'pending') ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: YellowButton(
                                  label: 'Mark Paid',
                                  onPressed: () => _markPaid(w),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: YellowButton(
                                  label: 'Reject',
                                  outline: true,
                                  onPressed: () => _reject(w),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------------
// SOS alerts.
// ------------------------------------------------------------------

class SosAlertsView extends StatefulWidget {
  const SosAlertsView({super.key});

  @override
  State<SosAlertsView> createState() => _SosAlertsViewState();
}

class _SosAlertsViewState extends State<SosAlertsView> {
  Future<List<SosEvent>>? _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _future = appState.firebase.fetchActiveSos();
    });
  }

  Future<void> _resolve(SosEvent event) async {
    try {
      await appState.firebase.setSosResolved(event.id);
      if (!mounted) return;
      showMessage(context, 'SOS resolved.');
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('SOS alerts')),
      body: FutureBuilder<List<SosEvent>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return EmptyState(
              message: 'Could not load SOS alerts: ${snapshot.error}',
            );
          }
          final events = snapshot.data ?? [];
          if (events.isEmpty) {
            return const EmptyState(message: 'No active SOS alerts.');
          }
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.builder(
              itemCount: events.length,
              itemBuilder: (context, i) {
                final event = events[i];
                return Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InfoRow(label: 'User', value: event.userId),
                        InfoRow(
                          label: 'Ride',
                          value: event.rideId ?? '—',
                        ),
                        InfoRow(
                          label: 'Location',
                          value: '${event.lat}, ${event.lng}',
                        ),
                        InfoRow(label: 'Status', value: event.status),
                        const SizedBox(height: 12),
                        YellowButton(
                          label: 'Resolve',
                          onPressed: () => _resolve(event),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------------
// Manual wallet adjustment. Every adjustment needs a reason and is
// written to the audit log by the service.
// ------------------------------------------------------------------

class WalletAdjustView extends StatefulWidget {
  const WalletAdjustView({super.key});

  @override
  State<WalletAdjustView> createState() => _WalletAdjustViewState();
}

class _WalletAdjustViewState extends State<WalletAdjustView> {
  final _userIdController = TextEditingController();
  final _amountController = TextEditingController();
  final _reasonController = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _userIdController.dispose();
    _amountController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final adminId = _adminId(context);
    if (adminId == null) return;
    final uid = _userIdController.text.trim();
    final amount = int.tryParse(_amountController.text.trim());
    final reason = _reasonController.text.trim();
    if (uid.isEmpty) {
      showError(context, 'Enter the user id.');
      return;
    }
    if (amount == null || amount == 0) {
      showError(context, 'Enter a non-zero amount (use - for a debit).');
      return;
    }
    if (reason.isEmpty) {
      showError(context, 'A reason is required.');
      return;
    }
    setState(() => _busy = true);
    try {
      await appState.firebase.adjustWallet(
        uid: uid,
        amount: amount,
        note: reason,
        adminId: adminId,
      );
      if (!mounted) return;
      showMessage(context, 'Wallet adjusted by Rs $amount.');
      _amountController.clear();
      _reasonController.clear();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Wallet adjustment')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Credit or debit a wallet manually. Use a negative amount '
              'for a debit. A reason is required and the adjustment is '
              'logged.',
              style: AppText.subtitle,
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _userIdController,
              decoration: const InputDecoration(labelText: 'User id'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                signed: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Amount (Rs, + credit / - debit)',
                hintText: 'e.g. 500 or -200',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reasonController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Reason (required)',
              ),
            ),
            const SizedBox(height: 20),
            YellowButton(
              label: _busy ? 'Please wait…' : 'Apply adjustment',
              onPressed: _busy ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}
