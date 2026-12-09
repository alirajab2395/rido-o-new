import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Admin ride history: filter by state and date range, search by
/// ride / passenger / driver, and export the filtered list as CSV
/// to the clipboard.
class AdminRidesScreen extends StatefulWidget {
  const AdminRidesScreen({super.key});

  @override
  State<AdminRidesScreen> createState() => _AdminRidesScreenState();
}

class _AdminRidesScreenState extends State<AdminRidesScreen> {
  static const _states = [
    'All',
    'accepted',
    'driver_en_route',
    'arrived',
    'in_progress',
    'completed',
    'cancelled_by_passenger',
    'cancelled_by_driver',
    'expired',
    'no_show',
  ];

  String _statusFilter = 'All';
  DateTime? _from;
  DateTime? _to;
  Future<List<Ride>>? _future;
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _future = appState.firebase.fetchAllRides(
        from: _from,
        to: _to == null
            ? null
            : DateTime(_to!.year, _to!.month, _to!.day, 23, 59, 59),
        status: _statusFilter == 'All' ? null : _statusFilter,
      );
    });
  }

  Future<void> _pickDate(bool isFrom) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: (isFrom ? _from : _to) ?? DateTime.now(),
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _from = DateTime(picked.year, picked.month, picked.day);
      } else {
        _to = DateTime(picked.year, picked.month, picked.day);
      }
    });
    _reload();
  }

  String _dateLabel(DateTime? d) =>
      d == null ? '—' : '${d.day}/${d.month}/${d.year}';

  String _csvCell(String value) =>
      '"${value.replaceAll('"', '""')}"';

  Future<void> _exportCsv(List<Ride> rides) async {
    final buffer = StringBuffer(
      'id,date,passenger,driver,fare,commission,state\n',
    );
    for (final ride in rides) {
      final date = ride.createdAt == null
          ? ''
          : '${ride.createdAt!.year}-${ride.createdAt!.month.toString().padLeft(2, '0')}-${ride.createdAt!.day.toString().padLeft(2, '0')}';
      buffer.writeln([
        _csvCell(ride.id),
        _csvCell(date),
        _csvCell(ride.passengerId),
        _csvCell(ride.driverName.isEmpty ? ride.driverId : ride.driverName),
        ride.agreedFare,
        ride.commission,
        _csvCell(ride.state),
      ].join(','));
    }
    try {
      await Clipboard.setData(ClipboardData(text: buffer.toString()));
      if (!mounted) return;
      showMessage(context, 'CSV copied to clipboard');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rides')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  decoration: const InputDecoration(
                    labelText: 'Search ride, passenger or driver',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (value) =>
                      setState(() => _query = value.trim().toLowerCase()),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _statusFilter,
                        decoration:
                            const InputDecoration(labelText: 'Status'),
                        items: _states
                            .map(
                              (s) => DropdownMenuItem(
                                value: s,
                                child: Text(s),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() => _statusFilter = value);
                          _reload();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickDate(true),
                        child: Text('From: ${_dateLabel(_from)}'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickDate(false),
                        child: Text('To: ${_dateLabel(_to)}'),
                      ),
                    ),
                    if (_from != null || _to != null)
                      IconButton(
                        icon: const Icon(Icons.clear),
                        tooltip: 'Clear dates',
                        onPressed: () {
                          setState(() {
                            _from = null;
                            _to = null;
                          });
                          _reload();
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Ride>>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const LoadingView();
                }
                if (snapshot.hasError) {
                  return EmptyState(
                    message: 'Could not load rides: ${snapshot.error}',
                  );
                }
                var rides = snapshot.data ?? [];
                if (_query.isNotEmpty) {
                  rides = rides.where((r) {
                    return r.id.toLowerCase().contains(_query) ||
                        r.passengerId.toLowerCase().contains(_query) ||
                        r.driverId.toLowerCase().contains(_query) ||
                        r.driverName.toLowerCase().contains(_query);
                  }).toList();
                }
                if (rides.isEmpty) {
                  return const EmptyState(message: 'No rides found.');
                }
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: YellowButton(
                        label: 'Export CSV (${rides.length})',
                        outline: true,
                        onPressed: () => _exportCsv(rides),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: () async => _reload(),
                        child: ListView.builder(
                          itemCount: rides.length,
                          itemBuilder: (context, i) {
                            final ride = rides[i];
                            return Card(
                              margin: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 6,
                              ),
                              child: ListTile(
                                title: Text(
                                  '${ride.pickup.address} → ${ride.drop.address}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  '${ride.driverName} • ${ride.state}'
                                  '${ride.createdAt == null ? '' : ' • ${_dateLabel(ride.createdAt)}'}',
                                ),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      'Rs ${ride.agreedFare}',
                                      style: AppText.label,
                                    ),
                                    Text(
                                      'Fee Rs ${ride.commission}',
                                      style: AppText.subtitle,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
