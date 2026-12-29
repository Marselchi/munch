import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munchkin_companion/core/theme/app_theme.dart';
import 'package:munchkin_companion/core/widgets/anchored_menu.dart';
import 'package:munchkin_companion/core/widgets/animated_stat_text.dart';
import 'package:munchkin_companion/core/widgets/latest_change_banner.dart';
import 'package:munchkin_companion/core/widgets/status_chip.dart';
import 'package:munchkin_companion/core/widgets/traits_picker_sheet.dart';
import 'package:munchkin_companion/features/home/presentation/home_screen.dart';
import 'package:munchkin_companion/features/host_session/presentation/widgets/host_player_card.dart';
import 'package:munchkin_companion/features/host_session/presentation/widgets/level_change_sheet.dart';
import 'package:munchkin_companion/features/host_session/presentation/widgets/pending_requests_card.dart';
import 'package:munchkin_companion/features/player_session/presentation/join_screens/name_entry_screen.dart';
import 'package:munchkin_companion/features/player_session/presentation/widgets/gear_stepper.dart';
import 'package:munchkin_companion/features/player_session/presentation/widgets/level_request_sheet.dart';
import 'package:munchkin_companion/features/player_session/presentation/widgets/player_power_card.dart';
import 'package:munchkin_companion/features/rules/application/rules_controller.dart';
import 'package:munchkin_companion/features/rules/domain/rules_entities.dart';
import 'package:munchkin_companion/features/rules/presentation/entity_detail_screen.dart';
import 'package:munchkin_companion/features/rules/presentation/rule_article_screen.dart';
import 'package:munchkin_companion/sync/protocol/messages.dart';
import 'package:munchkin_companion/sync/protocol/models.dart';
import 'package:munchkin_companion/sync/server/host_session_engine.dart';

void main() {
  group('computeAnchoredMenuLayout', () {
    const overlay = Size(400, 800);
    const menu = Size(220, 200);

    test('bottom-right FAB with preferAbove opens above and originates at bottomRight', () {
      final layout = computeAnchoredMenuLayout(
        buttonRect: const Rect.fromLTWH(332, 720, 52, 52),
        overlaySize: overlay,
        menuSize: menu,
        preferAbove: true,
        preferAlignEnd: true,
        gap: 8,
      );

      expect(layout.opensAbove, isTrue);
      expect(layout.alignsEnd, isTrue);
      expect(layout.origin, Alignment.bottomRight);
      expect(layout.offset.dx, closeTo(384 - 220, 0.01));
      expect(layout.offset.dy, closeTo(720 - 8 - 200, 0.01));
    });

    test('top-right button opens below and originates at topRight', () {
      final layout = computeAnchoredMenuLayout(
        buttonRect: const Rect.fromLTWH(340, 24, 44, 44),
        overlaySize: overlay,
        menuSize: menu,
        preferAbove: false,
        preferAlignEnd: true,
        gap: 8,
      );

      expect(layout.opensAbove, isFalse);
      expect(layout.alignsEnd, isTrue);
      expect(layout.origin, Alignment.topRight);
      expect(layout.offset.dx, closeTo(384 - 220, 0.01));
      expect(layout.offset.dy, closeTo(68 + 8, 0.01));
    });

    test('bottom-row button with preferAbove=false flips above and originates at bottomRight', () {
      final layout = computeAnchoredMenuLayout(
        buttonRect: const Rect.fromLTWH(340, 720, 44, 44),
        overlaySize: overlay,
        menuSize: menu,
        preferAbove: false,
        preferAlignEnd: true,
        gap: 8,
      );

      expect(layout.opensAbove, isTrue);
      expect(layout.alignsEnd, isTrue);
      expect(layout.origin, Alignment.bottomRight);
      expect(layout.offset.dy, closeTo(720 - 8 - 200, 0.01));
    });

    test('top-left button originates at topLeft', () {
      final layout = computeAnchoredMenuLayout(
        buttonRect: const Rect.fromLTWH(16, 24, 44, 44),
        overlaySize: overlay,
        menuSize: menu,
        preferAbove: false,
        preferAlignEnd: false,
        gap: 8,
      );

      expect(layout.opensAbove, isFalse);
      expect(layout.alignsEnd, isFalse);
      expect(layout.origin, Alignment.topLeft);
      expect(layout.offset.dx, closeTo(16, 0.01));
      expect(layout.offset.dy, closeTo(76, 0.01));
    });

    test(
      'bottom-left button auto-flips above and originates at bottomLeft',
      () {
        final layout = computeAnchoredMenuLayout(
          buttonRect: const Rect.fromLTWH(16, 720, 44, 44),
          overlaySize: overlay,
          menuSize: menu,
          preferAbove: false,
          preferAlignEnd: false,
          gap: 8,
        );

        expect(layout.opensAbove, isTrue);
        expect(layout.alignsEnd, isFalse);
        expect(layout.origin, Alignment.bottomLeft);
        expect(layout.offset.dx, closeTo(16, 0.01));
        expect(layout.offset.dy, closeTo(720 - 8 - 200, 0.01));
      },
    );

    test('top-right button with preferAbove=true flips below and originates at topRight', () {
      final layout = computeAnchoredMenuLayout(
        buttonRect: const Rect.fromLTWH(340, 20, 44, 44),
        overlaySize: overlay,
        menuSize: menu,
        preferAbove: true,
        preferAlignEnd: true,
        gap: 8,
      );

      expect(layout.opensAbove, isFalse);
      expect(layout.origin, Alignment.topRight);
      expect(layout.offset.dy, closeTo(72, 0.01));
    });

    test('narrow screen clamping keeps menu in bounds and aims origin at button center', () {
      const narrowOverlay = Size(300, 600);
      const wideMenu = Size(260, 180);
      const button = Rect.fromLTWH(140, 400, 40, 40); // right=180, center=160

      final layout = computeAnchoredMenuLayout(
        buttonRect: button,
        overlaySize: narrowOverlay,
        menuSize: wideMenu,
        safePadding: const EdgeInsets.all(8),
        preferAbove: false,
        preferAlignEnd: true,
        gap: 8,
      );

      // Stays strictly inside safe bounds (16..284 horizontally)
      expect(layout.offset.dx, greaterThanOrEqualTo(16));
      expect(layout.offset.dx + wideMenu.width, lessThanOrEqualTo(284));
      // Clamped menu covers button center (160) well inside its width, so origin.x
      // points directly at button center instead of snapping to wrong extreme corner.
      final anchorX =
          layout.offset.dx + ((layout.origin.x + 1) / 2) * wideMenu.width;
      expect(anchorX, closeTo(button.center.dx, 1.0));
      expect(layout.origin.y, anyOf(equals(-1.0), equals(1.0)));
    });

    test('respects safePadding including bottom viewInsets', () {
      final layout = computeAnchoredMenuLayout(
        buttonRect: const Rect.fromLTWH(332, 420, 52, 52),
        overlaySize: overlay,
        menuSize: menu,
        safePadding: const EdgeInsets.only(bottom: 300),
        preferAbove: false,
        preferAlignEnd: true,
        gap: 8,
      );

      // Bottom safe area is 800 - 300 - 8 = 492, so space below is tiny and menu flips above.
      expect(layout.opensAbove, isTrue);
      expect(layout.offset.dy + menu.height, lessThanOrEqualTo(492));
      expect(layout.origin, Alignment.bottomRight);
    });
  });

  group('AnchoredMenuButton widget', () {
    testWidgets(
      'opens above FAB, animates smoothly, selects item, and dismisses',
      (tester) async {
        String? selected;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              floatingActionButton: AnchoredMenuButton<String>(
                tooltip: 'Меню',
                preferAbove: true,
                preferAlignEnd: true,
                backgroundColor: const Color(0xFF262932),
                customBorder: const CircleBorder(),
                onSelected: (v) => selected = v,
                itemBuilder: (_) => const [
                  AnchoredMenuItem(
                    value: 'a',
                    icon: Icons.add,
                    label: 'Добавить',
                  ),
                  AnchoredMenuDivider(),
                  AnchoredMenuItem(
                    value: 'b',
                    icon: Icons.history,
                    label: 'История',
                  ),
                  AnchoredMenuItem(
                    value: 'disabled',
                    icon: Icons.undo,
                    label: 'Отключено',
                    enabled: false,
                  ),
                ],
                icon: const Icon(Icons.more_horiz),
              ),
            ),
          ),
        );

        final buttonRect = tester.getRect(
          find.byType(AnchoredMenuButton<String>),
        );
        await tester.tap(find.byIcon(Icons.more_horiz));
        // Pump mid-animation frame to verify zero exceptions during transform/opacity paint
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(tester.takeException(), isNull);

        await tester.pumpAndSettle();

        final menuItemRect = tester.getRect(find.text('История'));
        expect(menuItemRect.bottom, lessThan(buttonRect.top));

        // Disabled item should not trigger onSelected or close menu
        await tester.tap(find.text('Отключено'));
        await tester.pumpAndSettle();
        expect(selected, isNull);
        expect(find.text('Добавить'), findsOneWidget);

        // Active item triggers onSelected and dismisses menu
        await tester.tap(find.text('Добавить'));
        await tester.pumpAndSettle();
        expect(selected, 'a');
        expect(find.text('Добавить'), findsNothing);
      },
    );

    testWidgets('dismisses when tapping barrier outside menu', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topRight,
              child: AnchoredMenuButton<String>(
                preferAbove: false,
                preferAlignEnd: true,
                onSelected: (_) {},
                itemBuilder: (_) => const [
                  AnchoredMenuItem(value: 'x', label: 'Пункт меню'),
                ],
                icon: const Icon(Icons.more_vert),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      expect(find.text('Пункт меню'), findsOneWidget);

      await tester.tapAt(const Offset(20, 400));
      await tester.pumpAndSettle();
      expect(find.text('Пункт меню'), findsNothing);
    });

    testWidgets('disabled AnchoredMenuButton does not open', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: AnchoredMenuButton<String>(
              enabled: false,
              onSelected: (_) {},
              itemBuilder: (_) => const [
                AnchoredMenuItem(value: 'x', label: 'Пункт меню'),
              ],
              icon: const Icon(Icons.add),
            ),
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      expect(find.text('Пункт меню'), findsNothing);
    });

    testWidgets(
      'menu flips above when button is near bottom with preferAbove=false',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomRight,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: AnchoredMenuButton<String>(
                    preferAbove: false,
                    preferAlignEnd: true,
                    onSelected: (_) {},
                    itemBuilder: (_) => const [
                      AnchoredMenuItem(value: '1', label: 'Убийство монстра'),
                      AnchoredMenuItem(
                        value: '2',
                        label: 'Продажа шмоток (1000 GP)',
                      ),
                      AnchoredMenuItem(value: '3', label: 'Помощь эльфа'),
                    ],
                    icon: const Icon(Icons.add),
                  ),
                ),
              ),
            ),
          ),
        );

        final buttonRect = tester.getRect(
          find.byType(AnchoredMenuButton<String>),
        );
        await tester.tap(find.byIcon(Icons.add));
        await tester.pumpAndSettle();

        final itemRect = tester.getRect(find.text('Помощь эльфа'));
        expect(itemRect.bottom, lessThan(buttonRect.top));
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Animated counters and ripple surfaces', () {
    testWidgets('AnimatedStatText updates smoothly up and down', (
      tester,
    ) async {
      int value = 3;
      late StateSetter setOuter;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, setState) {
                setOuter = setState;
                return AnimatedStatText(
                  value: value,
                  formatter: (v) => '+$v',
                  style: const TextStyle(fontSize: 20),
                );
              },
            ),
          ),
        ),
      );

      expect(find.text('+3'), findsOneWidget);
      setOuter(() => value = 5);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(find.text('+5'), findsOneWidget);

      setOuter(() => value = 2);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(find.text('+2'), findsOneWidget);
    });

    testWidgets(
      'LatestChangeBanner and StatusChip use Material + InkWell and handle taps',
      (tester) async {
        var bannerTapped = false;
        var chipTapped = false;

        final change = LevelApplied(
          seq: 1,
          eventId: 'evt-1',
          targetPlayerId: 'p1',
          delta: 1,
          prevLevel: 3,
          newLevel: 4,
          initiator: const HostInitiated(),
          reason: const LevelReason.monsterKill(),
          ts: DateTime(2026, 1, 1, 12, 0),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Column(
                children: [
                  LatestChangeBanner(
                    latestChange: change,
                    targetPlayerName: 'Алиса',
                    onTap: () => bannerTapped = true,
                  ),
                  StatusChip(
                    status: ConnectionStateStatus.connected,
                    onTap: () => chipTapped = true,
                  ),
                ],
              ),
            ),
          ),
        );

        await tester.tap(find.text('Алиса'));
        await tester.tap(find.text('В сети'));
        await tester.pumpAndSettle();

        expect(bannerTapped, isTrue);
        expect(chipTapped, isTrue);
      },
    );

    testWidgets(
      'HostPlayerCard + menu opens anchored menu and applies level reason',
      (tester) async {
        int? appliedDelta;
        LevelReason? appliedReason;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [allRuleEntitiesProvider.overrideWithValue(const [])],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: Scaffold(
                body: HostPlayerCard(
                  player: const Player(
                    id: 'p1',
                    name: 'Гриша',
                    level: 2,
                    gearPower: 3,
                  ),
                  isHostPlayer: true,
                  maxLevel: 10,
                  onApplyLevelChange: ({delta, setValue, required reason}) {
                    appliedDelta = delta;
                    appliedReason = reason;
                  },
                  onUpdateGear: (_) {},
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byIcon(Icons.add));
        await tester.pumpAndSettle();
        expect(find.text('Убийство монстра'), findsOneWidget);

        await tester.tap(find.text('Убийство монстра'));
        await tester.pumpAndSettle();
        expect(appliedDelta, 1);
        expect(appliedReason, const LevelReason.monsterKill());
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'GearStepper and PlayerPowerCard expose Material ink surface and animate changes',
      (tester) async {
        int gear = 4;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [allRuleEntitiesProvider.overrideWithValue(const [])],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: Scaffold(
                body: StatefulBuilder(
                  builder: (_, setState) => PlayerPowerCard(
                    player: Player(
                      id: 'p1',
                      name: 'Олег',
                      level: 3,
                      gearPower: gear,
                    ),
                    maxLevel: 10,
                    onGearChanged: (v) => setState(() => gear = v),
                    onRequestLevel: () {},
                  ),
                ),
              ),
            ),
          ),
        );

        final gearInkWell = find.descendant(
          of: find.byType(GearStepper),
          matching: find.byType(InkWell),
        );
        expect(gearInkWell, findsWidgets);

        // Verify the GearStepper's +gear InkWell paints on its darkSurface Material (not behind a Container)
        final gearValueInk = find.ancestor(
          of: find.text('+4'),
          matching: find.byType(InkWell),
        );
        expect(gearValueInk, findsOneWidget);
        final surfaceMaterial = tester.widget<Material>(
          find
              .ancestor(of: gearValueInk, matching: find.byType(Material))
              .first,
        );
        expect(surfaceMaterial.clipBehavior, Clip.antiAlias);

        await tester.tap(
          find.descendant(
            of: find.byType(GearStepper),
            matching: find.text('+1'),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle();
        expect(gear, 5);
        expect(find.text('+5'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'HomeScreen entrance animation settles and join bottom sheet opens cleanly',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const HomeScreen(),
            ),
          ),
        );
        // Mid-entrance frame
        await tester.pump(const Duration(milliseconds: 120));
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Подключиться к столу'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle();

        expect(find.text('Сканировать QR-код стола'), findsOneWidget);
        expect(find.text('Ввести адрес вручную'), findsOneWidget);
      },
    );

    testWidgets(
      'HostPlayerCard + menu at bottom edge stays within viewport and opens above button',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [allRuleEntitiesProvider.overrideWithValue(const [])],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: HostPlayerCard(
                    player: const Player(
                      id: 'p1',
                      name: 'Дима',
                      level: 2,
                      gearPower: 1,
                    ),
                    isHostPlayer: true,
                    maxLevel: 10,
                    onApplyLevelChange: ({delta, setValue, required reason}) {},
                    onUpdateGear: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );

        final plusRect = tester.getRect(find.byIcon(Icons.add));
        await tester.tap(find.byIcon(Icons.add));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle();

        final menuItemRect = tester.getRect(find.text('Другая причина…'));
        expect(plusRect.top, greaterThan(400));
        expect(menuItemRect.bottom, lessThan(plusRect.top));
      },
    );

    testWidgets(
      'wrapped menu that flips above reveals bottom item nearest trigger first',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Stack(
                children: [
                  Positioned(
                    right: 16,
                    top: 420,
                    child: AnchoredMenuButton<String>(
                      preferAbove: false,
                      preferAlignEnd: true,
                      onSelected: (_) {},
                      itemBuilder: (_) => const [
                        AnchoredMenuItem(
                          value: 'top',
                          label: 'Очень длинный первый пункт меню который точно перенесется на две строки',
                        ),
                        AnchoredMenuItem(
                          value: 'mid',
                          label: 'Очень длинный второй пункт меню который точно перенесется на две строки',
                        ),
                        AnchoredMenuItem(
                          value: 'bot',
                          label: 'Очень длинный третий пункт меню который точно перенесется на две строки',
                        ),
                      ],
                      icon: const Icon(Icons.add),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

        final btnRect = tester.getRect(find.byIcon(Icons.add));
        await tester.tap(find.byIcon(Icons.add));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 35));

        final topItemY = tester.getCenter(find.textContaining('первый')).dy;
        expect(topItemY, lessThan(btnRect.top));

        final topReveal = tester.renderObject(
          find
              .ancestor(
                of: find.textContaining('первый'),
                matching: find.byWidgetPredicate(
                  (w) => w.runtimeType.toString() == '_AnchoredMenuItemReveal',
                ),
              )
              .first,
        );
        final botReveal = tester.renderObject(
          find
              .ancestor(
                of: find.textContaining('третий'),
                matching: find.byWidgetPredicate(
                  (w) => w.runtimeType.toString() == '_AnchoredMenuItemReveal',
                ),
              )
              .first,
        );
        expect(
          debugAnchoredMenuItemOpacity(botReveal),
          greaterThan(debugAnchoredMenuItemOpacity(topReveal)!),
        );
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'AnchoredMenuButton hitTestChildren follows mid-flight scale transform',
      (tester) async {
        int tapCount = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomRight,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: AnchoredMenuButton<String>(
                    preferAbove: true,
                    preferAlignEnd: true,
                    onSelected: (_) => tapCount++,
                    itemBuilder: (_) => const [
                      AnchoredMenuItem(
                        value: 'top',
                        label: 'Верхний пункт меню',
                      ),
                      AnchoredMenuItem(
                        value: 'mid',
                        label: 'Средний пункт меню',
                      ),
                      AnchoredMenuItem(
                        value: 'bot',
                        label: 'Нижний пункт меню',
                      ),
                    ],
                    icon: const Icon(Icons.more_horiz),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byIcon(Icons.more_horiz));
        await tester.pumpAndSettle();
        final restingTopRect = tester.getRect(find.text('Верхний пункт меню'));

        // Close and reopen to sample early frame where top-left lies outside painted scaled card.
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.more_horiz));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 10));
        await tester.tapAt(
          Offset(restingTopRect.left + 4, restingTopRect.top + 1),
        );
        await tester.pumpAndSettle();
        expect(tapCount, 0);
      },
    );

    testWidgets(
      'AnchoredMenuButton in RTL aligns physical left edge for preferAlignEnd=true',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Align(
                  alignment:
                      AlignmentDirectional.topEnd, // physical top-left in RTL
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: AnchoredMenuButton<String>(
                      preferAbove: false,
                      preferAlignEnd: true,
                      onSelected: (_) {},
                      itemBuilder: (_) => const [
                        AnchoredMenuItem(value: 'a', label: 'Первый пункт'),
                        AnchoredMenuItem(value: 'b', label: 'Второй пункт'),
                      ],
                      icon: const Icon(Icons.more_vert),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        final btnRect = tester.getRect(find.byType(AnchoredMenuButton<String>));
        await tester.tap(find.byIcon(Icons.more_vert));
        await tester.pumpAndSettle();

        final menuMaterial = find
            .ancestor(
              of: find.text('Первый пункт'),
              matching: find.byType(Material),
            )
            .first;
        final menuRect = tester.getRect(menuMaterial);
        expect(menuRect.left, closeTo(btnRect.left, 1.0));
        expect(menuRect.top, greaterThan(btnRect.bottom));
      },
    );

    testWidgets(
      'AnchoredMenuButton respects live MediaQuery resize while open',
      (tester) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: AnchoredMenuButton<String>(
                    preferAbove: false,
                    preferAlignEnd: true,
                    onSelected: (_) {},
                    itemBuilder: (_) => const [
                      AnchoredMenuItem(value: '1', label: 'Один'),
                      AnchoredMenuItem(value: '2', label: 'Два'),
                      AnchoredMenuItem(value: '3', label: 'Три'),
                    ],
                    icon: const Icon(Icons.more_vert),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byIcon(Icons.more_vert));
        await tester.pumpAndSettle();

        // Simulate keyboard/resize shrinking height while menu is open.
        tester.view.viewInsets = const FakeViewPadding(bottom: 500);
        await tester.pumpAndSettle();
        final menuMaterial = find
            .ancestor(of: find.text('Один'), matching: find.byType(Material))
            .first;
        expect(tester.getRect(menuMaterial).bottom, lessThanOrEqualTo(300));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AnimatedStatText slides both outgoing and incoming text in same direction',
      (tester) async {
        int value = 5;
        late StateSetter setOuter;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Center(
                child: StatefulBuilder(
                  builder: (_, setState) {
                    setOuter = setState;
                    return AnimatedStatText(
                      value: value,
                      style: const TextStyle(fontSize: 32),
                    );
                  },
                ),
              ),
            ),
          ),
        );
        final restY = tester.getCenter(find.text('5')).dy;

        // Increment: 5 -> 6 moves both UP
        setOuter(() => value = 6);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 95));
        expect(tester.getCenter(find.text('5')).dy, lessThan(restY));
        expect(tester.getCenter(find.text('6')).dy, greaterThan(restY));
        await tester.pumpAndSettle();

        // Decrement: 6 -> 5 moves both DOWN
        setOuter(() => value = 5);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 95));
        expect(tester.getCenter(find.text('6')).dy, greaterThan(restY));
        expect(tester.getCenter(find.text('5')).dy, lessThan(restY));
        await tester.pumpAndSettle();
        expect(find.text('5'), findsOneWidget);
      },
    );

    testWidgets(
      'NameEntryScreen claim ElevatedButton is enabled and invokes onSeatClaimed',
      (tester) async {
        String? claimedId;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: NameEntryScreen(
              initialClaimableSeats: const [
                ClaimableSeat(
                  playerId: 'p9',
                  name: 'Борис',
                  level: 3,
                  gearPower: 2,
                  isLocal: true,
                ),
              ],
              onNameSubmitted: (_) {},
              onSeatClaimed: (s) => claimedId = s.playerId,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final btn = tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Занять'),
        );
        expect(btn.onPressed, isNotNull);
        await tester.tap(find.widgetWithText(ElevatedButton, 'Занять'));
        await tester.pumpAndSettle();
        expect(claimedId, 'p9');
      },
    );

    testWidgets(
      'Narrow phone layout (320-360px) has zero overflow across cards, sheets, and details',
      (tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [allRuleEntitiesProvider.overrideWithValue(const [])],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: Scaffold(
                body: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    PlayerPowerCard(
                      player: const Player(
                        id: 'p1',
                        name: 'Очень длинное имя манчкина',
                        level: 9,
                        gearPower: 999,
                      ),
                      maxLevel: 10,
                      onGearChanged: (_) {},
                      onRequestLevel: () {},
                    ),
                    PendingRequestsCard(
                      requests: [
                        PendingLevelRequest(
                          reqId: 'r1',
                          playerId: 'p1',
                          delta: 1,
                          reason: const LevelReason.monsterKill(),
                          createdAt: DateTime(2026),
                        ),
                      ],
                      getPlayerName: (_) =>
                          'Очень длинное имя игрока за столом',
                      onApprove: (_) {},
                      onDeny: (_) {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // 320px HostPlayerCard with symmetric 40x40 level - and + targets
        tester.view.physicalSize = const Size(320, 700);
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('host-card-320'),
            overrides: [allRuleEntitiesProvider.overrideWithValue(const [])],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: HostPlayerCard(
                    player: const Player(
                      id: 'p1',
                      name: 'Алекс',
                      level: 10,
                      gearPower: 123,
                    ),
                    isHostPlayer: true,
                    maxLevel: 20,
                    onApplyLevelChange: ({delta, setValue, required reason}) {},
                    onUpdateGear: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final minusSize = tester.getSize(
          find
              .ancestor(
                of: find.byIcon(Icons.remove),
                matching: find.byType(IconButton),
              )
              .first,
        );
        final plusSize = tester.getSize(
          find.byType(AnchoredMenuButton<LevelReason>),
        );
        expect(plusSize, minusSize);
      },
    );

    testWidgets(
      'EntityDetailScreen and TraitsPickerSheet handle narrow screen and keyboard without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          const ProviderScope(
            key: ValueKey('entity-detail-360'),
            child: MaterialApp(
              home: EntityDetailScreen(
                entity: RuleEntity(
                  id: 'e1',
                  kind: 'enhancer',
                  title: 'Супер-пупер класс',
                  setId: 'exp6',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // TraitsPickerSheet with keyboard open
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('traits-picker-keyboard'),
            overrides: [allRuleEntitiesProvider.overrideWithValue(const [])],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => ElevatedButton(
                    onPressed: () => TraitsPickerSheet.show(
                      context: ctx,
                      playerName: 'Игрок',
                      allEntities: const [
                        RuleEntity(
                          id: '1',
                          kind: 'class',
                          title: 'Воин',
                          setId: 'core',
                        ),
                      ],
                      initialSelected: const ['Воин'],
                      onSave: (_) {},
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Smooth page transition pushes and pops cleanly without exceptions',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => Navigator.of(ctx).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          const Scaffold(body: Text('Второй экран')),
                    ),
                  ),
                  child: const Text('Вперёд'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Вперёд'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle();
        expect(find.text('Второй экран'), findsOneWidget);

        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle();
        expect(find.text('Вперёд'), findsOneWidget);
      },
    );

    testWidgets(
      'rapid double-tap on AnchoredMenuItem does not pop underlying route',
      (tester) async {
        var selectedCount = 0;
        String? selectedValue;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => Navigator.of(ctx).push(
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Вложенный экран')),
                        body: Center(
                          child: AnchoredMenuButton<String>(
                            onSelected: (v) {
                              selectedCount++;
                              selectedValue = v;
                            },
                            itemBuilder: (_) => const [
                              AnchoredMenuItem(
                                value: 'pick',
                                label: 'Выбрать пункт',
                              ),
                            ],
                            icon: const Icon(Icons.more_vert),
                          ),
                        ),
                      ),
                    ),
                  ),
                  child: const Text('Открыть экран'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Открыть экран'));
        await tester.pumpAndSettle();
        expect(find.text('Вложенный экран'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.more_vert));
        await tester.pumpAndSettle();
        final itemFinder = find.text('Выбрать пункт');
        expect(itemFinder, findsOneWidget);

        // First tap pops the menu route. Invoke onTap again immediately (same
        // frame) and mid-reverse transition to verify the isCurrent guard stops
        // a duplicate activation from popping the underlying route.
        final inkWell = tester.widget<InkWell>(
          find.ancestor(of: itemFinder, matching: find.byType(InkWell)).first,
        );
        await tester.tap(itemFinder);
        inkWell.onTap?.call();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        expect(itemFinder, findsOneWidget);
        final midReverseInkWell = tester.widget<InkWell>(
          find.ancestor(of: itemFinder, matching: find.byType(InkWell)).first,
        );
        midReverseInkWell.onTap?.call();
        await tester.pumpAndSettle();

        expect(selectedCount, 1);
        expect(selectedValue, 'pick');
        expect(find.text('Вложенный экран'), findsOneWidget);
        expect(find.text('Выбрать пункт'), findsNothing);
      },
    );

    testWidgets(
      'tapping AnchoredMenuItem while barrier-dismissing does not select or pop route',
      (tester) async {
        var selectedCount = 0;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => Navigator.of(ctx).push(
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Вложенный экран')),
                        body: Align(
                          alignment: Alignment.topRight,
                          child: AnchoredMenuButton<String>(
                            onSelected: (_) => selectedCount++,
                            itemBuilder: (_) => const [
                              AnchoredMenuItem(
                                value: 'pick',
                                label: 'Выбрать пункт',
                              ),
                            ],
                            icon: const Icon(Icons.more_vert),
                          ),
                        ),
                      ),
                    ),
                  ),
                  child: const Text('Открыть экран'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Открыть экран'));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.more_vert));
        await tester.pumpAndSettle();

        await tester.tapAt(const Offset(20, 400));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        final itemFinder = find.text('Выбрать пункт');
        expect(itemFinder, findsOneWidget);
        final inkWell = tester.widget<InkWell>(
          find.ancestor(of: itemFinder, matching: find.byType(InkWell)).first,
        );
        inkWell.onTap?.call();
        await tester.pumpAndSettle();

        expect(selectedCount, 0);
        expect(find.text('Вложенный экран'), findsOneWidget);
      },
    );

    testWidgets(
      'RuleArticleScreen bottomNavigationBar wraps without overflow on narrow width and large text',
      (tester) async {
        tester.view.physicalSize = const Size(260, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(260, 640),
                  textScaler: TextScaler.linear(1.4),
                ),
                child: RuleArticleScreen(
                  title: 'Очень длинный заголовок правила',
                  content: 'Текст правила для проверки переноса кнопок.',
                  badge: 'Правила',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Назад'), findsOneWidget);
        expect(find.text('К столу'), findsOneWidget);
      },
    );

    testWidgets(
      'EntityDetailScreen bottomNavigationBar wraps without overflow on narrow width and large text',
      (tester) async {
        tester.view.physicalSize = const Size(260, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(260, 640),
                  textScaler: TextScaler.linear(1.4),
                ),
                child: EntityDetailScreen(
                  entity: RuleEntity(
                    id: 'e1',
                    kind: 'class',
                    title: 'Воин',
                    setId: 'core',
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Назад'), findsOneWidget);
        expect(find.text('К столу'), findsOneWidget);
      },
    );

    testWidgets(
      'LevelChangeSheet and LevelRequestSheet apply SafeArea(top: false) and softened gold preview border',
      (tester) async {
        tester.view.physicalSize = const Size(320, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        const player = Player(id: 'p1', name: 'Алекс', level: 3, gearPower: 2);

        for (final isHost in [true, false]) {
          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey('sheet-$isHost'),
              theme: AppTheme.darkTheme,
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 740),
                  padding: EdgeInsets.only(bottom: 34),
                ),
                child: Scaffold(
                  body: Builder(
                    builder: (ctx) => ElevatedButton(
                      onPressed: () {
                        if (isHost) {
                          LevelChangeSheet.show(
                            context: ctx,
                            player: player,
                            maxLevel: 10,
                            onConfirm: ({delta, setValue, required reason}) {},
                          );
                        } else {
                          LevelRequestSheet.show(
                            context: ctx,
                            player: player,
                            maxLevel: 10,
                            onConfirm: ({delta, setValue, required reason}) {},
                          );
                        }
                      },
                      child: const Text('Открыть'),
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.tap(find.text('Открыть'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          final sheetType = isHost ? LevelChangeSheet : LevelRequestSheet;
          final safeArea = tester.widget<SafeArea>(
            find
                .descendant(
                  of: find.byType(sheetType),
                  matching: find.byType(SafeArea),
                )
                .first,
          );
          expect(safeArea.top, isFalse);
          expect(safeArea.bottom, isTrue);

          final previewContainer = tester.widget<Container>(
            find
                .ancestor(
                  of: find.byIcon(Icons.arrow_forward),
                  matching: find.byType(Container),
                )
                .first,
          );
          final decoration = previewContainer.decoration! as BoxDecoration;
          final border = decoration.border! as Border;
          expect(border.top.width, closeTo(1.2, 0.001));
          expect(border.top.color.a, closeTo(0.55, 0.01));
        }
      },
    );
  });
}
