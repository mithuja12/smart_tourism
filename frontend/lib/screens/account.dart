// account.dart
import 'package:flutter/material.dart';
import '../auth.dart';
import '../layout.dart';
import 'api_service.dart';
import 'planner.dart';

/// The signed-in user's saved trips, and signing out.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  late Future<List<Map<String, dynamic>>> _trips = ApiService.getTrips();
  final String _email = Auth.user.value?.email ?? '';

  void _reload() => setState(() {
        _trips = ApiService.getTrips();
      });

  void _say(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _delete(Map<String, dynamic> trip) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${trip['title']}"?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep it'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await ApiService.deleteTrip(trip['id'] as int);
      if (mounted) _reload();
    } catch (e) {
      if (mounted) _say(e.toString());
    }
  }

  Future<void> _signOut() async {
    try {
      await Auth.backend!.signOut();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) _say(e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Your account')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(top: 8, bottom: 40),
        child: PageWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_email, style: text.bodyLarge),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _signOut, child: const Text('Sign out')),
              const SizedBox(height: 32),
              Text('Saved trips', style: text.headlineSmall),
              const SizedBox(height: 8),
              FutureBuilder(
                future: _trips,
                builder: (context, result) {
                  if (result.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (result.hasError) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${result.error}', style: text.bodyMedium),
                        TextButton(onPressed: _reload, child: const Text('Try again')),
                      ],
                    );
                  }
                  final trips = result.data!;
                  if (trips.isEmpty) {
                    return Text(
                      'No trips yet. Make a plan, then choose "Save this trip".',
                      style: text.bodyMedium,
                    );
                  }
                  return EvenGrid(
                    columns: isWide(context) ? 3 : 1,
                    gap: 12,
                    children: [
                      for (final trip in trips)
                        Panel(
                          child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(trip['title'] as String,
                              style: text.titleMedium),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => _TripScreen(trip: trip),
                            ),
                          ),
                          trailing: IconButton(
                            tooltip: 'Delete ${trip['title']}',
                            onPressed: () => _delete(trip),
                            icon: const Icon(Icons.delete_outline_rounded),
                          ),
                        ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TripScreen extends StatelessWidget {
  final Map<String, dynamic> trip;

  const _TripScreen({required this.trip});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(trip['title'] as String)),
        body: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 40),
          child: PageWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Saved plan. Weather and crowds may have changed since.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                PlanView(plan: trip['plan'] as Map<String, dynamic>),
              ],
            ),
          ),
        ),
      );
}
