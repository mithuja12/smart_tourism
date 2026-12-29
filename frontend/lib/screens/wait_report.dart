// wait_report.dart
import 'package:flutter/material.dart';
import '../theme.dart';
import 'api_service.dart';

/// Asks how long the visitor waited at [place] and sends it to the backend.
///
/// Returns the updated `crowd` and `alternatives`, or null if nothing was sent.
Future<Map<String, dynamic>?> showWaitReport(
  BuildContext context,
  String place,
) =>
    showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      builder: (_) => _WaitReportSheet(place: place),
    );

class _WaitReportSheet extends StatefulWidget {
  final String place;

  const _WaitReportSheet({required this.place});

  @override
  State<_WaitReportSheet> createState() => _WaitReportSheetState();
}

class _WaitReportSheetState extends State<_WaitReportSheet> {
  static const _waits = {
    0: 'No wait',
    5: '5 min',
    10: '10 min',
    20: '20 min',
    30: '30 min',
    45: '45 min',
    60: '1 hour',
    90: '1.5 hours',
    120: '2 hours or more',
  };
  static const _times = {
    0: 'Just now',
    1: '1 hour ago',
    2: '2 hours ago',
    4: '4 hours ago',
    6: '6 hours ago',
  };

  int? _wait;
  int _hoursAgo = 0;
  bool _sending = false;
  String? _error;

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final updated = await ApiService.reportWait(
        place: widget.place,
        waitMinutes: _wait!,
        hoursAgo: _hoursAgo,
      );
      if (mounted) Navigator.pop(context, updated);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = e.toString();
      });
    }
  }

  Widget _choices(
    Map<int, String> options,
    int? selected,
    ValueChanged<int> onSelected,
  ) {
    final colors = context.colors;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final MapEntry(key: value, value: label) in options.entries)
          ChoiceChip(
            label: Text(label),
            selected: value == selected,
            showCheckmark: false,
            backgroundColor: colors.background,
            selectedColor: colors.teal,
            side: BorderSide(color: colors.border),
            labelStyle: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: value == selected ? colors.onAccent : colors.text,
            ),
            onSelected:
                _sending ? null : (_) => setState(() => onSelected(value)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('How long did you wait?', style: text.titleLarge),
            const SizedBox(height: 4),
            Text(
              'At ${widget.place}. Your answer is anonymous and improves the '
              'estimate for everyone.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: 16),
            _choices(_waits, _wait, (value) => _wait = value),
            const SizedBox(height: 20),
            Text('When was that?', style: text.titleMedium),
            const SizedBox(height: 10),
            _choices(_times, _hoursAgo, (value) => _hoursAgo = value),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(_error!, style: TextStyle(color: colors.red, fontSize: 13)),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _wait == null || _sending ? null : _send,
                child: Text(_sending ? 'Sending...' : 'Send'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
