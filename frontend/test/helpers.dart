import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_tourism/auth.dart';
import 'package:smart_tourism/screens/api_service.dart';
import 'package:smart_tourism/theme.dart';

http.Response json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

/// Shows [screen] on a tall phone, or a screen of another [width], with [handler] as the backend.
Future<void> open(
  WidgetTester tester,
  Widget screen,
  FutureOr<http.Response> Function(http.Request) handler,
  Future<void> Function() body, {
  double textScale = 1,
  double width = 360,
}) async {
  tester.view.physicalSize = Size(width, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await http.runWithClient(() async {
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(AppColors.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: screen,
    ));
    await tester.pumpAndSettle();
    await body();
  }, () => MockClient((request) async => handler(request)));
}

Map<String, dynamic> place(
  String slug,
  String name, {
  String region = 'Kodaikanal',
  String category = 'park',
  bool open = true,
  int wait = 8,
  String level = 'Low',
  Map<String, dynamic>? better,
}) =>
    {
      'slug': slug,
      'name': name,
      'category': category,
      'region': region,
      'region_slug': region.toLowerCase(),
      'state': 'Tamil Nadu',
      'opens': '09:00',
      'closes': '18:00',
      'open_now': open,
      'wait_minutes': wait,
      'crowd_level': level,
      'better_hour': better,
    };

/// Accepts the password "correct-horse".
class FakeAuth implements AuthBackend {
  final _users = StreamController<AppUser?>.broadcast(sync: true);
  bool confirmEmail = false;

  @override
  Stream<AppUser?> get users => _users.stream;
  @override
  bool get hasGoogle => true;
  @override
  Future<String?> token() async => 'token-1';

  void become(String? email) =>
      _users.add(email == null ? null : (id: email, email: email));

  @override
  Future<void> signIn(String email, String password) async {
    if (password != 'correct-horse') {
      throw ApiException('Invalid login credentials');
    }
    become(email);
  }

  @override
  Future<bool> signUp(String email, String password) async {
    if (!confirmEmail) become(email);
    return !confirmEmail;
  }

  @override
  Future<void> signInWithGoogle() async => become('google@example.com');
  @override
  Future<void> signOut() async => become(null);
}
