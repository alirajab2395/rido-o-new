import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Admin complaint inbox: filter by status, open a complaint to
/// read the full text, change its status and leave admin notes.
class AdminComplaintsScreen extends StatefulWidget {
  const AdminComplaintsScreen({super.key});

  @override
  State<AdminComplaintsScreen> createState() => _AdminComplaintsScreenState();
}

class _AdminComplaintsScreenState extends State<AdminComplaintsScreen> {
  static const _filters = ['All', 'Open', 'In Progress', 'Resolved'];

  String _filter = 'All';
  Future<List<Complaint>>? _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _future = appState.firebase.fetchComplaints();
    });
  }

  Future<void> _showDetail(Complaint complaint) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) =>
          _ComplaintDetailDialog(complaint: complaint),
    );
    if (changed == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Complaints')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 8,
              children: _filters.map((filter) {
                return ChoiceChip(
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
                  onSelected: (_) => setState(() => _filter = filter),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Complaint>>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const LoadingView();
                }
                if (snapshot.hasError) {
                  return EmptyState(
                    message: 'Could not load complaints: ${snapshot.error}',
                  );
                }
                var complaints = snapshot.data ?? [];
                if (_filter != 'All') {
                  complaints = complaints
                      .where((c) => c.status == _filter)
                      .toList();
                }
                if (complaints.isEmpty) {
                  return EmptyState(
                    message: _filter == 'All'
                        ? 'No complaints.'
                        : 'No $_filter complaints.',
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView.builder(
                    itemCount: complaints.length,
                    itemBuilder: (context, i) {
                      final complaint = complaints[i];
                      return Card(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        child: ListTile(
                          title: Text(
                            complaint.type.isEmpty
                                ? 'Complaint'
                                : complaint.type,
                            style: AppText.label,
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Ride: ${complaint.rideId}',
                                style: AppText.subtitle,
                              ),
                              Text(
                                complaint.text,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                          trailing: Text(
                            complaint.status,
                            style: AppText.body.copyWith(
                              color: complaint.status == 'Resolved'
                                  ? AppColors.green
                                  : complaint.status == 'In Progress'
                                      ? AppColors.amber
                                      : AppColors.red,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          onTap: () => _showDetail(complaint),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ComplaintDetailDialog extends StatefulWidget {
  final Complaint complaint;

  const _ComplaintDetailDialog({required this.complaint});

  @override
  State<_ComplaintDetailDialog> createState() =>
      _ComplaintDetailDialogState();
}

class _ComplaintDetailDialogState extends State<_ComplaintDetailDialog> {
  late String _status;
  late final TextEditingController _notesController;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _status = widget.complaint.status;
    _notesController =
        TextEditingController(text: widget.complaint.adminNotes);
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final adminId = appState.user?.uid;
    if (adminId == null) {
      showError(context, 'Admin session missing — please log in again.');
      return;
    }
    setState(() => _busy = true);
    try {
      await appState.firebase.setComplaintStatus(
        widget.complaint.id,
        _status,
        _notesController.text.trim(),
        adminId: adminId,
      );
      if (!mounted) return;
      showMessage(context, 'Complaint updated.');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final complaint = widget.complaint;
    return AlertDialog(
      title: Text(
        complaint.type.isEmpty ? 'Complaint' : complaint.type,
      ),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            InfoRow(label: 'Ride', value: complaint.rideId),
            InfoRow(label: 'From', value: complaint.fromUserId),
            InfoRow(label: 'Against', value: complaint.againstUserId),
            const SizedBox(height: 12),
            const Text('Complaint', style: AppText.label),
            const SizedBox(height: 4),
            Text(complaint.text, style: AppText.body),
            const SizedBox(height: 16),
            const Text('Status', style: AppText.label),
            DropdownButton<String>(
              value: _status,
              isExpanded: true,
              items: const ['Open', 'In Progress', 'Resolved']
                  .map(
                    (s) => DropdownMenuItem(value: s, child: Text(s)),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _status = value);
              },
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _notesController,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Admin notes',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _busy ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
