import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munchkin_companion/core/theme/app_theme.dart';
import 'package:munchkin_companion/features/host_session/application/host_session_controller.dart';
import 'package:munchkin_companion/features/host_session/presentation/host_game_screen.dart';
import 'package:munchkin_companion/features/host_session/presentation/host_lobby_screen.dart';
import 'package:munchkin_companion/features/host_session/presentation/widgets/add_player_dialog.dart';
import 'package:munchkin_companion/features/host_session/presentation/widgets/host_player_card.dart';
import 'package:munchkin_companion/features/player_session/presentation/join_screens/name_entry_screen.dart';
import 'package:munchkin_companion/features/rules/application/rules_controller.dart';
import 'package:munchkin_companion/sync/protocol/messages.dart';
import 'package:munchkin_companion/sync/protocol/models.dart';
import 'package:munchkin_companion/sync/server/host_session_engine.dart';
import 'package:munchkin_companion/sync/server/ws_server.dart';

class _TestHostSessionNotifier extends HostSessionNotifier {
  final HostSessionState initialState;
  _TestHostSessionNotifier(this.initialState);

  @override
  HostSessionState? build() => initialState;

  @override
  void addLocalPlayer(String name, {bool isOffline = false}) {
    initialState.engine.addLocalPlayer(name, isOffline: isOffline);
    state = state?.copyWith(updateTick: (state?.updateTick ?? 0) + 1);
  }
}

void main() {
  group('AddPlayerDialog', () {
    testWidgets('defaults offline checkbox to false and submits checked state', (
      tester,
    ) async {
      String? addedName;
      bool? addedOffline;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => AddPlayerDialog.show(
                  context,
                  onAdd: (name, isOffline) {
                    addedName = name;
                    addedOffline = isOffline;
                  },
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      final checkbox = tester.widget<CheckboxListTile>(
        find.byType(CheckboxListTile),
      );
      expect(checkbox.value, isFalse);

      await tester.enterText(find.byType(TextField), 'Саша');
      await tester.tap(find.text('Офлайн-игрок'));
      await tester.pumpAndSettle();

      final checkedBox = tester.widget<CheckboxListTile>(
        find.byType(CheckboxListTile),
      );
      expect(checkedBox.value, isTrue);

      await tester.tap(find.text('Добавить'));
      await tester.pumpAndSettle();

      expect(addedName, 'Саша');
      expect(addedOffline, isTrue);
    });

    testWidgets('defaults empty name to Игрок when submitted unchecked', (
      tester,
    ) async {
      String? addedName;
      bool? addedOffline;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => AddPlayerDialog.show(
                  context,
                  onAdd: (name, isOffline) {
                    addedName = name;
                    addedOffline = isOffline;
                  },
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Добавить'));
      await tester.pumpAndSettle();

      expect(addedName, 'Игрок');
      expect(addedOffline, isFalse);
    });
  });

  group('HostPlayerCard offline vs disconnected display', () {
    testWidgets(
      'offline player shows Офлайн badge at full opacity without reconnecting indicator and allows gear edit',
      (tester) async {
        int? updatedGear;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [allRuleEntitiesProvider.overrideWithValue(const [])],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: Scaffold(
                body: HostPlayerCard(
                  player: const Player(
                    id: 'off-1',
                    name: 'Олег',
                    level: 2,
                    gearPower: 3,
                    ownerId: 'host-1',
                    isOffline: true,
                  ),
                  isHostPlayer: false,
                  isDisconnected: true,
                  maxLevel: 10,
                  onApplyLevelChange: ({delta, setValue, required reason}) {},
                  onUpdateGear: (v) => updatedGear = v,
                ),
              ),
            ),
          ),
        );

        final opacity = tester.widget<AnimatedOpacity>(
          find.byType(AnimatedOpacity),
        );
        expect(opacity.opacity, 1.0);
        expect(find.text('Офлайн'), findsOneWidget);
        expect(find.text('Переподключение…'), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsNothing);

        await tester.tap(find.text('ШМОТКИ'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '7');
        await tester.tap(find.text('Сохранить'));
        await tester.pumpAndSettle();
        expect(updatedGear, 7);
      },
    );

    testWidgets(
      'non-offline disconnected player remains dimmed with Переподключение indicator',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [allRuleEntitiesProvider.overrideWithValue(const [])],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: Scaffold(
                body: HostPlayerCard(
                  player: const Player(
                    id: 'on-1',
                    name: 'Вася',
                    level: 2,
                    gearPower: 3,
                  ),
                  isHostPlayer: false,
                  isDisconnected: true,
                  maxLevel: 10,
                  onApplyLevelChange: ({delta, setValue, required reason}) {},
                  onUpdateGear: (_) {},
                ),
              ),
            ),
          ),
        );

        final opacity = tester.widget<AnimatedOpacity>(
          find.byType(AnimatedOpacity),
        );
        expect(opacity.opacity, 0.65);
        expect(find.text('Переподключение…'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.text('Офлайн'), findsNothing);
      },
    );
  });

  group('HostLobbyScreen and HostGameScreen offline integration', () {
    testWidgets(
      'HostLobbyScreen shows Офлайн subtitle and hides deputy/transfer actions for offline player',
      (tester) async {
        final engine = HostSessionEngine(hostPlayerName: 'Ведущий');
        try {
          engine.addLocalPlayer('Олег', isOffline: true);

          final server = HostWebSocketServer(onClientConnected: (_) {});
          final mockState = HostSessionState(
            engine: engine,
            server: server,
            hostIps: const ['127.0.0.1'],
            port: 8787,
          );

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                hostSessionProvider.overrideWith(
                  () => _TestHostSessionNotifier(mockState),
                ),
                hostHotspotVpnWarningProvider.overrideWith(
                  (ref) async => false,
                ),
              ],
              child: MaterialApp(
                theme: AppTheme.darkTheme,
                home: const HostLobbyScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Олег'), findsOneWidget);
          expect(find.text('Офлайн'), findsOneWidget);

          await tester.ensureVisible(find.byIcon(Icons.more_vert));
          await tester.pumpAndSettle();
          await tester.tap(find.byIcon(Icons.more_vert));
          await tester.pumpAndSettle();

          expect(find.text('Назначить заместителем'), findsNothing);
          expect(find.text('Сделать ведущим'), findsNothing);
          expect(find.text('Исключить'), findsOneWidget);
        } finally {
          engine.dispose();
        }
      },
    );

    testWidgets(
      'HostGameScreen renders offline player without Переподключение and hides deputy/transfer options',
      (tester) async {
        final engine = HostSessionEngine(hostPlayerName: 'Ведущий');
        try {
          engine.addLocalPlayer('Олег', isOffline: true);
          engine.addLocalPlayer('ЖдётТелефон');

          final server = HostWebSocketServer(onClientConnected: (_) {});
          final mockState = HostSessionState(
            engine: engine,
            server: server,
            hostIps: const ['127.0.0.1'],
            port: 8787,
          );

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                hostSessionProvider.overrideWith(
                  () => _TestHostSessionNotifier(mockState),
                ),
                allRuleEntitiesProvider.overrideWithValue(const []),
              ],
              child: MaterialApp(
                theme: AppTheme.darkTheme,
                home: const HostGameScreen(),
              ),
            ),
          );
          // Use bounded pump instead of pumpAndSettle because ЖдётТелефон keeps
          // a spinning CircularProgressIndicator while disconnected.
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          expect(find.text('Офлайн'), findsOneWidget);
          expect(find.text('Переподключение…'), findsOneWidget);
          expect(find.byType(CircularProgressIndicator), findsOneWidget);

          // First more_vert button belongs to offline Олег
          await tester.ensureVisible(find.byIcon(Icons.more_vert).first);
          await tester.pump(const Duration(milliseconds: 100));
          await tester.tap(find.byIcon(Icons.more_vert).first);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          expect(find.text('Назначить "Олег" заместителем'), findsNothing);
          expect(find.text('Сделать "Олег" ведущим стола'), findsNothing);
          expect(find.text('Исключить игрока "Олег"'), findsOneWidget);
        } finally {
          engine.dispose();
        }
      },
    );

    testWidgets(
      'NameEntryScreen displays offline player seat as claimable with Офлайн label',
      (tester) async {
        ClaimableSeat? claimed;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: NameEntryScreen(
              initialClaimableSeats: const [
                ClaimableSeat(
                  playerId: 'off-1',
                  name: 'Олег',
                  level: 4,
                  gearPower: 6,
                  isLocal: true,
                  isOffline: true,
                ),
              ],
              onSeatClaimed: (seat) => claimed = seat,
              onNameSubmitted: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Олег'), findsOneWidget);
        expect(find.textContaining('(Офлайн)'), findsOneWidget);

        await tester.tap(find.text('Занять'));
        await tester.pumpAndSettle();

        expect(claimed?.playerId, 'off-1');
        expect(claimed?.isOffline, isTrue);
      },
    );
  });
}
