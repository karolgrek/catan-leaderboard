import 'dart:io';
import 'dart:ui' as ui;

import 'package:catan_leaderboard/models/session_model.dart';
import 'package:catan_leaderboard/models/user_model.dart';
import 'package:catan_leaderboard/ui/theme/app_theme.dart';
import 'package:catan_leaderboard/ui/widgets/catan_world_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<UserModel> buildMembers() => [
        UserModel(uid: 'u1', email: 'karol@example.com', name: 'Karol'),
        UserModel(uid: 'u2', email: 'lucia@example.com', name: 'Lucia'),
        UserModel(uid: 'u3', email: 'martin@example.com', name: 'Martin'),
        UserModel(uid: 'u4', email: 'lukas@example.com', name: 'Lukáš'),
        UserModel(uid: 'u5', email: 'zuzka@example.com', name: 'Zuzka'),
      ];

  List<SessionModel> buildSessions() => [
        SessionModel(
          id: 's3',
          groupId: 'g1',
          date: DateTime(2026, 10, 21),
          notes: '',
          selectedPlayers: ['u1', 'u2', 'u3', 'u5'],
          isActive: false,
          rounds: [
            RoundModel(
              id: 'r4',
              players: ['u1', 'u2', 'u3', 'u5'],
              winnerUid: 'u1',
              isActive: false,
            ),
          ],
        ),
        SessionModel(
          id: 's2',
          groupId: 'g1',
          date: DateTime(2026, 10, 14),
          notes: '',
          selectedPlayers: ['u1', 'u2', 'u3', 'u4', 'u5'],
          isActive: false,
          rounds: [
            RoundModel(
              id: 'r2',
              players: ['u1', 'u2', 'u3', 'u4', 'u5'],
              winnerUid: 'u2',
              isActive: false,
            ),
            RoundModel(
              id: 'r3',
              players: ['u1', 'u2', 'u3', 'u4', 'u5'],
              winnerUid: 'u5',
              isActive: false,
            ),
          ],
        ),
        SessionModel(
          id: 's1',
          groupId: 'g1',
          date: DateTime(2026, 10, 7),
          notes: '',
          selectedPlayers: ['u1', 'u2', 'u3', 'u4'],
          isActive: false,
          rounds: [
            RoundModel(
              id: 'r1',
              players: ['u1', 'u2', 'u3', 'u4'],
              winnerUid: 'u1',
              isActive: false,
            ),
          ],
        ),
      ];

  testWidgets('CatanWorldMap renders Variation B hex tiles across viewports', (
    WidgetTester tester,
  ) async {
    final GlobalKey boundaryKey = GlobalKey();
    tester.view.physicalSize = const Size(390 * 2, 760 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: RepaintBoundary(
            key: boundaryKey,
            child: SizedBox(
              width: 390,
              height: 760,
              child: CatanWorldMap(
                sessions: buildSessions(),
                members: buildMembers(),
                isFullScreen: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CatanWorldMap), findsOneWidget);
    expect(find.text('Catan Trail'), findsOneWidget);

    final String? previewOut = Platform.environment['MAP_PREVIEW_OUT'];
    if (previewOut != null && previewOut.isNotEmpty) {
      await tester.runAsync(() async {
        final RenderRepaintBoundary boundary =
            boundaryKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final ui.Image image = await boundary.toImage(pixelRatio: 2.0);
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null) {
          final outFile = File(previewOut);
          await outFile.parent.create(recursive: true);
          await outFile.writeAsBytes(byteData.buffer.asUint8List());
        }
      });
    }

    // Also verify wide desktop viewport renders cleanly without overflow
    tester.view.physicalSize = const Size(900 * 2, 760 * 2);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: SizedBox(
            width: 900,
            height: 760,
            child: CatanWorldMap(
              sessions: buildSessions(),
              members: buildMembers(),
              isFullScreen: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('CatanWorldMap virtualizes offscreen nodes on large histories', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390 * 2, 760 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final members = buildMembers();
    final manySessions = List<SessionModel>.generate(
      30,
      (i) => SessionModel(
        id: 'vs_$i',
        groupId: 'g1',
        date: DateTime(2026, 12, 1).subtract(Duration(days: i * 7)),
        notes: '',
        selectedPlayers: ['u1', 'u2', 'u3', 'u4'],
        isActive: false,
        rounds: [
          RoundModel(
            id: 'vr_$i',
            players: ['u1', 'u2', 'u3', 'u4'],
            winnerUid: members[i % members.length].uid,
            isActive: false,
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: SizedBox(
            width: 390,
            height: 760,
            child: CatanWorldMap(
              sessions: manySessions,
              members: members,
              isFullScreen: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Top nodes are mounted, bottom-most node is virtualized out of tree.
    expect(find.byKey(const ValueKey('compass')), findsOneWidget);
    expect(find.byKey(const ValueKey('date_vs_0')), findsOneWidget);
    expect(find.byKey(const ValueKey('date_vs_29')), findsNothing);

    // Dragging down unmounts the top compass/nodes.
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -1800));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('compass')), findsNothing);
    expect(find.byKey(const ValueKey('date_vs_0')), findsNothing);

    // Jumping to the end mounts the bottom-most session signpost.
    final ScrollableState scrollable =
        tester.state<ScrollableState>(find.byType(Scrollable));
    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('date_vs_29')), findsOneWidget);
  });

  testWidgets('CatanWorldMap updates displayed winner when round data mutates', (
    WidgetTester tester,
  ) async {
    final members = buildMembers();
    final initialSessions = [
      SessionModel(
        id: 'sig_s1',
        groupId: 'g1',
        date: DateTime(2026, 11, 1),
        notes: '',
        selectedPlayers: ['u1', 'u2', 'u3', 'u4'],
        isActive: false,
        rounds: [
          RoundModel(
            id: 'sig_r1',
            players: ['u1', 'u2', 'u3', 'u4'],
            winnerUid: 'u1',
            isActive: false,
          ),
        ],
      ),
    ];
    final updatedSessions = [
      initialSessions.first.copyWith(
        rounds: [
          RoundModel(
            id: 'sig_r1',
            players: ['u1', 'u2', 'u3', 'u4'],
            winnerUid: 'u2',
            isActive: false,
          ),
        ],
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: CatanWorldMap(
            sessions: initialSessions,
            members: members,
            isFullScreen: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Karol'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: CatanWorldMap(
            sessions: updatedSessions,
            members: members,
            isFullScreen: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Lucia'), findsOneWidget);
  });
}
