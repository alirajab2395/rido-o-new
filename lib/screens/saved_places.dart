import 'package:flutter/material.dart';

import '../models.dart';
import '../services/location_service.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Saved places (Home / Work / Other) for the signed-in rider.
/// Places come from Firestore; new ones are found with the real
/// Google Geocoding search.
class SavedPlacesScreen extends StatefulWidget {
  const SavedPlacesScreen({super.key});

  @override
  State<SavedPlacesScreen> createState() => _SavedPlacesScreenState();
}

class _SavedPlacesScreenState extends State<SavedPlacesScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<PlaceResult> _results = [];
  bool _searching = false;

  Stream<List<SavedPlace>>? _placesStream;

  @override
  void initState() {
    super.initState();
    final uid = appState.user?.uid;
    if (uid != null) {
      _placesStream = appState.firebase.savedPlacesStream(uid);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search(String query) async {
    if (query.trim().isEmpty) {
      setState(() => _results = []);
      return;
    }
    setState(() => _searching = true);
    try {
      final results = await LocationService.searchPlaces(query.trim());
      if (!mounted) return;
      setState(() {
        _results = results;
        _searching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _searching = false);
      showError(context, e);
    }
  }

  Future<void> _pickLabelAndSave(PlaceResult result) async {
    const labels = ['Home', 'Work', 'Other'];
    final label = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Save this place as'),
        children: labels
            .map(
              (label) => SimpleDialogOption(
                onPressed: () => Navigator.of(context).pop(label),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(label, style: AppText.body),
                ),
              ),
            )
            .toList(),
      ),
    );
    if (label == null || !mounted) return;
    final uid = appState.user?.uid;
    if (uid == null) {
      showError(context, 'You are not signed in.');
      return;
    }
    try {
      await appState.firebase.savePlace(
        uid,
        SavedPlace(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          label: label,
          address: result.address,
          lat: result.lat,
          lng: result.lng,
        ),
      );
      if (!mounted) return;
      setState(() {
        _results = [];
        _searchController.clear();
      });
      showMessage(context, 'Saved "$label".');
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
    }
  }

  Future<void> _delete(SavedPlace place) async {
    final uid = appState.user?.uid;
    if (uid == null) return;
    try {
      await appState.firebase.deletePlace(uid, place.id);
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_placesStream == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Saved places')),
        body: const EmptyState(message: 'You are not signed in.'),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Saved places')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                labelText: 'Add a place',
                hintText: 'Search a place in Chakwal',
                suffixIcon: _searching
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: AppColors.yellow,
                            strokeWidth: 2,
                          ),
                        ),
                      )
                    : IconButton(
                        icon: const Icon(Icons.search),
                        onPressed: () => _search(_searchController.text),
                      ),
              ),
              textInputAction: TextInputAction.search,
              onSubmitted: _search,
            ),
            if (_results.isNotEmpty)
              ..._results.map(
                (result) => ListTile(
                  leading:
                      const Icon(Icons.place, color: AppColors.yellow),
                  title: Text(result.address, style: AppText.body),
                  onTap: () => _pickLabelAndSave(result),
                ),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: StreamBuilder<List<SavedPlace>>(
                stream: _placesStream,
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
                  final places = snapshot.data ?? [];
                  if (places.isEmpty) {
                    return const EmptyState(
                      message:
                          'No saved places yet.\nSearch above to add Home, Work or another place.',
                    );
                  }
                  return ListView.builder(
                    itemCount: places.length,
                    itemBuilder: (context, i) {
                      final place = places[i];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          leading: const Icon(
                            Icons.bookmark,
                            color: AppColors.yellow,
                          ),
                          title: Text(place.label, style: AppText.label),
                          subtitle: Text(
                            place.address,
                            style: AppText.subtitle,
                          ),
                          trailing: IconButton(
                            icon: const Icon(
                              Icons.delete,
                              color: AppColors.red,
                            ),
                            onPressed: () => _delete(place),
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
      ),
    );
  }
}
