// start_picker.dart
import 'package:flutter/material.dart';
import '../theme.dart';
import 'api_service.dart';

/// Where each day of a trip starts and ends.
typedef StartPoint = ({String name, double lat, double lon});

/// Lets the user search for their hotel near [regionName].
///
/// Returns null if they close it without choosing.
Future<StartPoint?> showStartPicker(
  BuildContext context, {
  required String region,
  required String regionName,
}) =>
    showModalBottomSheet<StartPoint>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      builder: (_) => _StartPicker(region: region, regionName: regionName),
    );

class _StartPicker extends StatefulWidget {
  final String region;
  final String regionName;

  const _StartPicker({required this.region, required this.regionName});

  @override
  State<_StartPicker> createState() => _StartPickerState();
}

class _StartPickerState extends State<_StartPicker> {
  final _query = TextEditingController();
  bool _isLoading = false;
  String? _message;
  List<Map<String, dynamic>> _results = const [];

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _query.text.trim();
    if (_isLoading) return;
    if (query.length < 3) {
      setState(() => _message = 'Type at least 3 letters.');
      return;
    }
    setState(() {
      _isLoading = true;
      _message = null;
      _results = const [];
    });
    try {
      final results = await ApiService.search(widget.region, query);
      if (!mounted) return;
      setState(() {
        _results = results;
        if (results.isEmpty) {
          _message = 'Nothing found near ${widget.regionName}. '
              'Try a nearby road or landmark instead.';
        }
      });
    } catch (e) {
      if (mounted) setState(() => _message = e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        // Keeps the results above the on-screen keyboard.
        padding: const EdgeInsets.all(24) +
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Where are you staying?', style: text.titleLarge),
            const SizedBox(height: 14),
            TextField(
              controller: _query,
              autofocus: true,
              maxLength: 100,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              style: TextStyle(color: colors.text),
              decoration: InputDecoration(
                hintText: 'Hotel, road or landmark',
                counterText: '',
                fillColor: colors.background,
                suffixIcon: IconButton(
                  tooltip: 'Search',
                  onPressed: _search,
                  icon: Icon(Icons.search_rounded, color: colors.teal),
                ),
              ),
            ),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Text(_message!, style: text.bodyMedium),
              ),
            for (final result in _results)
              // ListTile needs a Material ancestor to paint its ink on.
              Material(
                color: Colors.transparent,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.place_rounded, color: colors.teal),
                  title: Text(result['name'] as String),
                  subtitle: Text(
                    result['address'] as String,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.pop<StartPoint>(context, (
                    name: result['name'] as String,
                    lat: (result['lat'] as num).toDouble(),
                    lon: (result['lon'] as num).toDouble(),
                  )),
                ),
              ),
            const SizedBox(height: 14),
            Text(
              'Search by OpenStreetMap. © OpenStreetMap contributors',
              style: TextStyle(color: colors.muted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
