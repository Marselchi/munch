import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:munchkin_companion/core/constants/app_constants.dart';
import 'package:munchkin_companion/core/theme/app_colors.dart';
import 'package:munchkin_companion/core/widgets/anchored_menu.dart';
import 'package:munchkin_companion/core/widgets/animated_stat_text.dart';
import 'package:munchkin_companion/core/widgets/latest_change_banner.dart';
import 'package:munchkin_companion/core/widgets/traits_picker_sheet.dart';
import 'package:munchkin_companion/features/level_history/presentation/history_screen.dart';
import 'package:munchkin_companion/features/host_session/application/host_session_controller.dart';
import 'package:munchkin_companion/features/host_session/presentation/host_game_screen.dart';
import 'package:munchkin_companion/features/player_session/application/player_session_controller.dart';
import 'package:munchkin_companion/features/rules/application/rules_controller.dart';
import 'package:munchkin_companion/features/rules/presentation/rules_search_screen.dart';
import 'package:munchkin_companion/sync/common/connection_status.dart';
import 'package:munchkin_companion/sync/protocol/models.dart';

import 'widgets/level_request_sheet.dart';
import 'widgets/player_power_card.dart';

class PlayerGameScreen extends ConsumerStatefulWidget {
  const PlayerGameScreen({super.key});

  @override
  ConsumerState<PlayerGameScreen> createState() => _PlayerGameScreenState();
}

class _PlayerGameScreenState extends ConsumerState<PlayerGameScreen>
    with WidgetsBindingObserver {
  String? _activeReqId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Immediate reconnect on app foreground (crucial for iOS background socket drops)
      ref.read(clientSessionProvider.notifier).retryReconnect();
    }
  }

  void _openHistory() {
    final entries = ref.read(clientHistoryEntriesProvider);
    final engine = ref.read(clientSessionProvider)?.engine;

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HistoryScreen(
          entries: entries,
          getPlayerName: (id) =>
              engine?.snapshot?.players
                  .firstWhere(
                    (p) => p.id == id,
                    orElse: () => Player(id: id, name: 'Игрок'),
                  )
                  .name ??
              'Игрок',
        ),
      ),
    );
  }

  void _showQrCodeDialog() {
    final clientState = ref.read(clientSessionProvider);
    final engine = clientState?.engine;
    if (engine == null || engine.snapshot == null) return;

    final snap = engine.snapshot!;
    final qrPayload = QrPayload(
      marker: AppConstants.appMarker,
      version: snap.protocolVersion,
      sessionId: snap.sessionId,
      sessionName: snap.name,
      hostIps: engine.hostIps,
      port: engine.port,
    );
    final qrString = jsonEncode(qrPayload.toJson());

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF1E2127),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.darkCardBorder),
        ),
        child: SizedBox(
          width: 320,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Подключение к столу',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.close,
                        size: 20,
                        color: AppColors.textSecondary,
                      ),
                      onPressed: () => Navigator.of(ctx).pop(),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 36,
                        height: 36,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: QrImageView(
                      data: qrString,
                      version: QrVersions.auto,
                      size: 200,
                      backgroundColor: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Порт: ${engine.port} • IP: ${engine.hostIps.join(", ")}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  icon: const Icon(Icons.copy, size: 16),
                  label: const Text('Скопировать код стола'),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: qrString));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Код стола скопирован в буфер обмена'),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showTraitsPicker(Player selfPlayer) {
    final allEntities = ref.read(allRuleEntitiesProvider);

    TraitsPickerSheet.show(
      context: context,
      playerName: selfPlayer.name,
      allEntities: allEntities,
      initialSelected: selfPlayer.traitIds,
      onSave: (newTraits) {
        ref.read(clientSessionProvider.notifier).updateSelfTraits(newTraits);
      },
    );
  }

  Future<void> _leaveTable() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.darkSurface,
        title: const Text('Покинуть стол?'),
        content: const Text('Вы отключитесь от текущей игровой сессии.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentCrimson,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Покинуть'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      ref.read(clientSessionProvider.notifier).leaveSession();
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<HostSessionState?>(hostSessionProvider, (prev, next) {
      if (next != null && mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            settings: const RouteSettings(name: '/table'),
            builder: (_) => const HostGameScreen(),
          ),
        );
      }
    });

    ref.listen<int>(
      clientSessionProvider.select((s) => s?.rulesSyncCount ?? 0),
      (prev, next) {
        if (prev != null && next > prev && mounted) {
          final msg =
              ref.read(clientSessionProvider)?.lastRulesSyncMessage ??
              'Карты обновлены от ведущего.';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
          );
        }
      },
    );

    final clientState = ref.watch(clientSessionProvider);
    if (clientState == null) {
      return const Scaffold(body: Center(child: Text('Подключение закрыто.')));
    }

    final connectionStatus = ref.watch(clientConnectionStatusProvider);
    final selfPlayer = ref.watch(clientSelfPlayerProvider);
    final playerIds = ref.watch(clientPlayerIdsProvider);
    final latestChange = ref.watch(clientLatestChangeProvider);
    final engine = clientState.engine;
    final maxLevel =
        engine.snapshot?.settings.maxLevel ?? AppConstants.defaultMaxLevel;

    return Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: AnchoredMenuButton<String>(
        tooltip: 'Меню управления',
        preferAbove: true,
        preferAlignEnd: true,
        gap: 10,
        backgroundColor: const Color(0xFF262932),
        elevation: 4,
        shadowColor: Colors.black.withValues(alpha: 0.45),
        customBorder: const CircleBorder(
          side: BorderSide(color: Color(0xFF434856), width: 1.2),
        ),
        openBorder: CircleBorder(
          side: BorderSide(
            color: AppColors.primaryGold.withValues(alpha: 0.7),
            width: 1.4,
          ),
        ),
        childBuilder: (context, isOpen) => SizedBox(
          width: 52,
          height: 52,
          child: Center(
            child: AnimatedRotation(
              turns: isOpen ? 0.25 : 0.0,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              child: Icon(
                Icons.more_horiz,
                size: 26,
                color: isOpen ? AppColors.primaryGold : AppColors.textPrimary,
              ),
            ),
          ),
        ),
        onSelected: (val) {
          switch (val) {
            case 'qr':
              _showQrCodeDialog();
              break;
            case 'rules':
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const RulesSearchScreen()),
              );
              break;
            case 'history':
              _openHistory();
              break;
            case 'leave':
              _leaveTable();
              break;
          }
        },
        itemBuilder: (ctx) => const [
          AnchoredMenuItem(
            value: 'qr',
            icon: Icons.qr_code,
            label: 'QR-код / Код стола',
          ),
          AnchoredMenuItem(
            value: 'rules',
            icon: Icons.menu_book,
            label: 'Справочник правил',
          ),
          AnchoredMenuItem(
            value: 'history',
            icon: Icons.history,
            label: 'История изменений',
          ),
          AnchoredMenuDivider(),
          AnchoredMenuItem(
            value: 'leave',
            icon: Icons.exit_to_app,
            label: 'Покинуть стол',
            color: AppColors.accentCrimson,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Reconnection / disconnected banner
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: connectionStatus == SyncConnectionStatus.reconnecting
                  ? Material(
                      color: AppColors.secondaryAmber.withValues(alpha: 0.16),
                      child: InkWell(
                        onTap: () => ref
                            .read(clientSessionProvider.notifier)
                            .retryReconnect(),
                        child: const SizedBox(
                          width: double.infinity,
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 16,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.secondaryAmber,
                                  ),
                                ),
                                SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Связь потеряна. Автоматическое переподключение…',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.secondaryAmber,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    )
                  : connectionStatus == SyncConnectionStatus.disconnected
                  ? Material(
                      color: AppColors.accentCrimson.withValues(alpha: 0.16),
                      child: InkWell(
                        onTap: () => ref
                            .read(clientSessionProvider.notifier)
                            .retryReconnect(),
                        child: const SizedBox(
                          width: double.infinity,
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 16,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.refresh,
                                  size: 14,
                                  color: AppColors.accentCrimson,
                                ),
                                SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Связь потеряна. Нажмите для переподключения',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.accentCrimson,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            // Latest Change Banner
            LatestChangeBanner(
              latestChange: latestChange,
              targetPlayerName: latestChange != null
                  ? engine.snapshot?.players
                        .firstWhere(
                          (p) => p.id == latestChange.targetPlayerId,
                          orElse: () => Player(id: '', name: 'Игрок'),
                        )
                        .name
                  : null,
              onTap: _openHistory,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 88),
                children: [
                  // Own Dominating Power Card
                  if (selfPlayer != null) ...[
                    PlayerPowerCard(
                      player: selfPlayer,
                      maxLevel: maxLevel,
                      isPendingRequest:
                          _activeReqId != null &&
                          engine.isRequestPending(_activeReqId!),
                      onGearChanged: (newGear) {
                        ref
                            .read(clientSessionProvider.notifier)
                            .updateSelfGearPower(newGear);
                      },
                      onRequestLevel: () {
                        LevelRequestSheet.show(
                          context: context,
                          player: selfPlayer,
                          maxLevel: maxLevel,
                          onConfirm: ({delta, setValue, required reason}) {
                            try {
                              final reqId = ref
                                  .read(clientSessionProvider.notifier)
                                  .requestLevelChange(
                                    delta: delta,
                                    setValue: setValue,
                                    reason: reason,
                                  );
                              setState(() => _activeReqId = reqId);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Запрос отправлен ведущему стола.',
                                  ),
                                ),
                              );
                            } catch (e) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(e.toString()),
                                  backgroundColor: AppColors.accentCrimson,
                                ),
                              );
                            }
                          },
                        );
                      },
                      onEditTraits: () => _showTraitsPicker(selfPlayer),
                    ),
                  ],
                  const SizedBox(height: 16),
                  // Other Players Section
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    child: Text(
                      'Другие игроки за столом',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  ...playerIds.where((id) => id != selfPlayer?.id).map((
                    otherId,
                  ) {
                    final other = ref.watch(clientPlayerProvider(otherId));
                    if (other == null) return const SizedBox.shrink();

                    return Card(
                      color: AppColors.darkCard,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 16,
                              backgroundColor: AppColors.darkSurface,
                              child: Text(
                                other.name.isNotEmpty
                                    ? other.name[0].toUpperCase()
                                    : '?',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    other.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                  if (other.traitIds.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      other.traitIds.join(', '),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryGold.withValues(
                                      alpha: 0.14,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: AppColors.primaryGold.withValues(
                                        alpha: 0.55,
                                      ),
                                      width: 1.2,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Text(
                                        'УРОВЕНЬ',
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.5,
                                          color: AppColors.primaryGold,
                                        ),
                                      ),
                                      AnimatedStatText(
                                        value: other.level,
                                        style: const TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w900,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    AnimatedStatText(
                                      value: other.totalPower,
                                      formatter: (v) => 'Сила $v',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    AnimatedStatText(
                                      value: other.gearPower,
                                      formatter: (v) => 'Шмот +$v',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
