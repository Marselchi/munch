import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../persistence/settings_store.dart';
import '../../../sync/client/client_session_engine.dart';
import '../../../sync/common/connection_status.dart';
import '../../../sync/common/discovery_beacon.dart';
import '../../../sync/common/event_log.dart';
import '../../../sync/common/network_binder.dart';
import '../../../sync/protocol/messages.dart';
import '../../../sync/protocol/models.dart';
import '../../../sync/server/ws_server.dart';
import '../../host_session/application/host_session_controller.dart';
import '../../rules/application/rules_controller.dart';
import '../../rules/domain/rules_overrides.dart';

class ClientSessionState {
  final ClientSessionEngine engine;
  final SyncConnectionStatus connectionStatus;
  final int updateTick;
  final String? lastErrorMessage;
  final String? lastRulesSyncMessage;
  final int rulesSyncCount;
  final List<ClaimableSeat> claimableSeats;

  const ClientSessionState({
    required this.engine,
    required this.connectionStatus,
    this.updateTick = 0,
    this.lastErrorMessage,
    this.lastRulesSyncMessage,
    this.rulesSyncCount = 0,
    this.claimableSeats = const [],
  });

  ClientSessionState copyWith({
    ClientSessionEngine? engine,
    SyncConnectionStatus? connectionStatus,
    int? updateTick,
    String? lastErrorMessage,
    String? lastRulesSyncMessage,
    int? rulesSyncCount,
    List<ClaimableSeat>? claimableSeats,
  }) {
    return ClientSessionState(
      engine: engine ?? this.engine,
      connectionStatus: connectionStatus ?? this.connectionStatus,
      updateTick: updateTick ?? this.updateTick,
      lastErrorMessage: lastErrorMessage ?? this.lastErrorMessage,
      lastRulesSyncMessage: lastRulesSyncMessage ?? this.lastRulesSyncMessage,
      rulesSyncCount: rulesSyncCount ?? this.rulesSyncCount,
      claimableSeats: claimableSeats ?? this.claimableSeats,
    );
  }
}

class ClientSessionNotifier extends Notifier<ClientSessionState?> {
  ClientBeaconListener? _beaconListener;
  ClientSessionEngine? _activeEngine;

  @override
  ClientSessionState? build() {
    ref.onDispose(() {
      _beaconListener?.stop();
      _activeEngine?.dispose();
      NetworkBinder.unbindFromNetwork();
    });
    return null;
  }

  Future<bool> joinSession({
    required String playerName,
    required List<String> hostIps,
    required int port,
    String? token,
    String? playerId,
    String? claimPlayerId,
  }) async {
    // Bind Android process to physical Wi-Fi (excluding VPN)
    await NetworkBinder.bindToPhysicalWifi();

    state?.engine.dispose();
    _beaconListener?.stop();

    final myIps = await HostWebSocketServer.getHostIpAddresses();
    var currentRulesState = ref.read(rulesProvider);
    if (currentRulesState.isLoading || currentRulesState.rulesHash.isEmpty) {
      await ref.read(rulesProvider.notifier).loadRules();
      currentRulesState = ref.read(rulesProvider);
    }

    final engine = ClientSessionEngine(
      playerName: playerName,
      hostIps: hostIps,
      port: port,
      initialToken: token,
      initialPlayerId: playerId,
      claimPlayerId: claimPlayerId,
      listenIps: myIps,
      rulesHash: currentRulesState.rulesHash.isNotEmpty
          ? currentRulesState.rulesHash
          : null,
    );

    engine.onRulesSynced = (hash, overridesJson) async {
      final remoteOverrides = RulesOverrides.fromJson(overridesJson);
      final updated = await ref
          .read(rulesProvider.notifier)
          .applySyncedOverrides(remoteOverrides);
      engine.rulesHash = updated.rulesHash;
      if (state != null) {
        final count = remoteOverrides.totalCount;
        final msg = count > 0
            ? 'Карты обновлены от ведущего ($count прав.)'
            : 'Карты сброшены к стандарту ведущего';
        state = state!.copyWith(
          lastRulesSyncMessage: msg,
          rulesSyncCount: state!.rulesSyncCount + 1,
          updateTick: state!.updateTick + 1,
        );
      }
    };

    engine.onStartLocalServer = () async {
      final server = HostWebSocketServer(
        onClientConnected: (channel) {
          engine.node?.hostRole?.handleIncomingConnection(channel);
        },
      );
      await server.start();
      return server;
    };

    engine.onPromotedToHost = (server, hostRole) {
      ref
          .read(hostSessionProvider.notifier)
          .adoptPromotedHost(
            clientEngine: engine,
            server: server,
            hostRole: hostRole,
          );
    };

    final beaconListener = ClientBeaconListener();
    beaconListener.onBeaconReceived = (beacon) {
      engine.handleDiscoveredBeacon(beacon);
    };
    await beaconListener.start();
    _beaconListener = beaconListener;
    _activeEngine = engine;

    state = ClientSessionState(
      engine: engine,
      connectionStatus: SyncConnectionStatus.reconnecting,
      updateTick: 0,
    );

    engine.onStatusChanged = (status) {
      if (state != null) {
        state = state!.copyWith(
          connectionStatus: status,
          updateTick: state!.updateTick + 1,
        );
      }
    };

    engine.onStateUpdated = () {
      if (state != null) {
        // Save session state to disk for background recovery
        if (engine.snapshot != null &&
            engine.playerId != null &&
            engine.token != null) {
          SettingsStore.saveActiveReconnectSession(
            ReconnectSessionData(
              sessionId: engine.snapshot!.sessionId,
              playerId: engine.playerId!,
              token: engine.token!,
              hostIps: hostIps,
              port: port,
              playerName: playerName,
              sessionName: engine.snapshot!.name,
            ),
          );
        }

        state = state!.copyWith(updateTick: state!.updateTick + 1);
      }
    };

    engine.onJoinRejected = (code, message) {
      if (state != null) {
        state = state!.copyWith(
          lastErrorMessage: '[$code] $message',
          updateTick: state!.updateTick + 1,
        );
      }
    };

    engine.onSeatTakeoverOffered = (seats) {
      if (state != null) {
        state = state!.copyWith(
          claimableSeats: seats,
          updateTick: state!.updateTick + 1,
        );
      }
    };

    engine.onClaimableSeatsReceived = (seats) {
      if (state != null) {
        state = state!.copyWith(
          claimableSeats: seats,
          updateTick: state!.updateTick + 1,
        );
      }
    };

    engine.onSessionEnded = (reason) {
      SettingsStore.clearActiveReconnectSession();
      if (state != null) {
        state = state!.copyWith(
          lastErrorMessage: 'Игра завершена: $reason',
          updateTick: state!.updateTick + 1,
        );
      }
    };

    return await engine.start();
  }

  Future<bool> claimSeat(String playerId, [String? newName]) async {
    return await state?.engine.claimSeat(
          playerId: playerId,
          newName: newName,
        ) ??
        false;
  }

  void fetchClaimableSeats() {
    state?.engine.fetchClaimableSeats();
  }

  String requestLevelChange({
    int? delta,
    int? setValue,
    required LevelReason reason,
  }) {
    if (state == null) throw StateError('Нет активной игровой сессии.');
    return state!.engine.requestLevelChange(
      delta: delta,
      setValue: setValue,
      reason: reason,
    );
  }

  void updateSelfGearPower(int power) {
    state?.engine.updateGearPower(power);
  }

  void updateSelfTraits(List<String> traitIds) {
    state?.engine.updateTraits(traitIds);
  }

  void retryReconnect() {
    state?.engine.triggerImmediateReconnect();
  }

  void leaveSession() {
    SettingsStore.clearActiveReconnectSession();
    _beaconListener?.stop();
    _beaconListener = null;
    _activeEngine?.leave();
    _activeEngine = null;
    NetworkBinder.unbindFromNetwork();
    state = null;
  }
}

final clientSessionProvider =
    NotifierProvider<ClientSessionNotifier, ClientSessionState?>(
      ClientSessionNotifier.new,
    );

// --- Sliced Providers for Granular Client UI Rebuilds ---

final clientSessionTickProvider = Provider<int>((ref) {
  return ref.watch(clientSessionProvider.select((s) => s?.updateTick ?? 0));
});

final clientConnectionStatusProvider = Provider<SyncConnectionStatus>((ref) {
  return ref.watch(
    clientSessionProvider.select(
      (s) => s?.connectionStatus ?? SyncConnectionStatus.disconnected,
    ),
  );
});

final clientPlayerIdsProvider = Provider<List<String>>((ref) {
  ref.watch(clientSessionTickProvider);
  final clientState = ref.watch(clientSessionProvider);
  return clientState?.engine.players.map((p) => p.id).toList() ?? const [];
});

final clientPlayerProvider = Provider.family<Player?, String>((ref, playerId) {
  ref.watch(clientSessionTickProvider);
  final clientState = ref.watch(clientSessionProvider);
  if (clientState == null) return null;
  final players = clientState.engine.players;
  try {
    return players.firstWhere((p) => p.id == playerId);
  } catch (_) {
    return null;
  }
});

final clientSelfPlayerProvider = Provider<Player?>((ref) {
  ref.watch(clientSessionTickProvider);
  final clientState = ref.watch(clientSessionProvider);
  return clientState?.engine.selfPlayer;
});

final clientPowerProvider = Provider.family<int, String>((ref, playerId) {
  final player = ref.watch(clientPlayerProvider(playerId));
  return player?.totalPower ?? 0;
});

final clientLatestChangeProvider = Provider<LevelApplied?>((ref) {
  ref.watch(clientSessionTickProvider);
  final clientState = ref.watch(clientSessionProvider);
  return clientState?.engine.eventLog.latestActiveChange;
});

final clientHistoryEntriesProvider = Provider<List<HistoryEntry>>((ref) {
  ref.watch(clientSessionTickProvider);
  final clientState = ref.watch(clientSessionProvider);
  return clientState?.engine.eventLog.getHistory() ?? const [];
});

final clientLastErrorMessageProvider = Provider<String?>((ref) {
  return ref.watch(clientSessionProvider.select((s) => s?.lastErrorMessage));
});

final clientClaimableSeatsProvider = Provider<List<ClaimableSeat>>((ref) {
  return ref.watch(
    clientSessionProvider.select((s) => s?.claimableSeats ?? const []),
  );
});
