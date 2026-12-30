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
    _showReport(
      context,
      _ReportSheet<int>(
        question: 'How long did you wait?',
        about: 'At $place. Your answer is anonymous and improves the '
            'estimate for everyone.',
        answers: const {
          0: 'No wait',
          5: '5 min',
          10: '10 min',
          20: '20 min',
          30: '30 min',
          45: '45 min',
          60: '1 hour',
          90: '1.5 hours',
          120: '2 hours or more',
        },
        send: (wait, hoursAgo) => ApiService.reportWait(
          place: place,
          waitMinutes: wait,
          hoursAgo: hoursAgo,
        ),
      ),
    );

/// Asks how hard it was to park at [place] and sends it to the backend.
///
/// Returns the updated `parking`, or null if nothing was sent.
Future<Map<String, dynamic>?> showParkingReport(
  BuildContext context,
  String place,
) =>
    _showReport(
      context,
      _ReportSheet<String>(
        question: 'How was the parking?',
        about: 'At $place. Your answer is anonymous and helps the next '
            'visitors.',
        answers: const {
          'easy': 'Easy to park',
          'hard': 'Hard to find a space',
          'full': 'Full',
        },
        send: (answer, hoursAgo) => ApiService.reportParking(
          place: place,
          answer: answer,
          hoursAgo: hoursAgo,
        ),
      ),
    );

Future<Map<String, dynamic>?> _showReport(BuildContext context, Widget sheet) =>
    showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      builder: (_) => sheet,
    );

class _ReportSheet<T extends Object> extends StatefulWidget {
  final String question;
  final String about;
  final Map<T, String> answers;
  final Future<Map<String, dynamic>> Function(T answer, int hoursAgo) send;

  const _ReportSheet({
    required this.question,
    required this.about,
    required this.answers,
    required this.send,
  });

  @override
  State<_ReportSheet<T>> createState() => _ReportSheetState<T>();
}

class _ReportSheetState<T extends Object> extends State<_ReportSheet<T>> {
  static const _times = {
    0: 'Just now',
    1: '1 hour ago',
    2: '2 hours ago',
    4: '4 hours ago',
    6: '6 hours ago',
  };

  T? _answer;
  int _hoursAgo = 0;
  bool _sending = false;
  String? _error;

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final updated = await widget.send(_answer!, _hoursAgo);
      if (mounted) Navigator.pop(context, updated);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = e.toString();
      });
    }
  }

  Widget _choices<V>(
    Map<V, String> options,
    V? selected,
    ValueChanged<V> onSelected,
  ) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final MapEntry(key: value, value: label) in options.entries)
          ChoiceChip(
            label: Text(label),
            selected: value == selected,
            showCheckmark: false,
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
            Text(widget.question, style: text.titleLarge),
            const SizedBox(height: 4),
            Text(widget.about, style: text.bodyMedium),
            const SizedBox(height: 16),
            _choices(widget.answers, _answer, (value) => _answer = value),
            const SizedBox(height: 20),
            Text('When was that?', style: text.titleMedium),
            const SizedBox(height: 10),
            _choices(_times, _hoursAgo, (value) => _hoursAgo = value),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(_error!, style: text.bodyMedium!.copyWith(color: colors.busy)),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _answer == null || _sending ? null : _send,
                child: Text(_sending ? 'Sending...' : 'Send'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
