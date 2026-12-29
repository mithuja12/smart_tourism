// lookup.dart
import 'package:flutter/material.dart';
import 'api_service.dart';

/// Shown when a search matches none of our places. Suggests what the user may
/// have meant, or says honestly what we know about it. Use a new key per query.
class LookupResult extends StatefulWidget {
  final String region;
  final String query;
  final ValueChanged<String> onOpen;

  const LookupResult({
    super.key,
    required this.region,
    required this.query,
    required this.onOpen,
  });

  @override
  State<LookupResult> createState() => _LookupResultState();
}

class _LookupResultState extends State<LookupResult> {
  late Future<Map<String, dynamic>> _result = _load();

  Future<Map<String, dynamic>> _load() =>
      ApiService.lookup(widget.region, widget.query);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FutureBuilder(
      future: _result,
      builder: (context, result) {
        if (result.connectionState != ConnectionState.done) {
          return Text('Looking for "${widget.query}"...', style: text.bodyLarge);
        }
        if (result.hasError) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${result.error}', style: text.bodyLarge),
              TextButton(
                onPressed: () => setState(() {
                  _result = _load();
                }),
                child: const Text('Try again'),
              ),
            ],
          );
        }
        final similar = (result.data!['did_you_mean'] as List).cast<String>();
        final onMap =
            (result.data!['on_map'] as List).cast<Map<String, dynamic>>();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (similar.isNotEmpty) ...[
              Text('Did you mean', style: text.titleMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final name in similar)
                    OutlinedButton(
                      onPressed: () => widget.onOpen(name),
                      child: Text(name),
                    ),
                ],
              ),
            ] else if (onMap.isEmpty)
              Text(
                'We could not find "${widget.query}" in or near Kodaikanal. '
                'Check the spelling. Other towns are not covered yet.',
                style: text.bodyLarge,
              )
            else ...[
              Text(
                'These are on the map, but we have no crowd estimates for them:',
                style: text.bodyLarge,
              ),
              for (final place in onMap) ...[
                const SizedBox(height: 14),
                Text(place['name'] as String, style: text.titleMedium),
                Text(place['address'] as String, style: text.bodySmall),
                TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: () => widget.onOpen(place['nearest'] as String),
                  child: Text(
                    'Nearest place we cover: ${place['nearest']}, '
                    '${place['nearest_km']} km',
                  ),
                ),
              ],
              Text('© OpenStreetMap contributors', style: text.bodySmall),
            ],
          ],
        );
      },
    );
  }
}
