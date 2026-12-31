import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:munchkin_companion/sync/protocol/envelope.dart';
import 'package:munchkin_companion/sync/protocol/messages.dart';
import 'package:munchkin_companion/sync/protocol/models.dart';

void main() {
  group('Protocol Codec and Envelope Tests', () {
    test('Envelope round-trip encoding and decoding', () {
      final env = Envelope.create(
        type: MessageType.joinRequest,
        sessionId: 'session-123',
        data: {'name': 'Манчкин', 'appVersion': 1},
      );

      final encoded = env.encode();
      final decoded = Envelope.decode(encoded);

      expect(decoded.v, 1);
      expect(decoded.type, MessageType.joinRequest);
      expect(decoded.sid, 'session-123');
      expect(decoded.data['name'], 'Манчкин');
      expect(decoded.data['appVersion'], 1);
    });

    test('JoinRequest and RejoinRequest serialize and deserialize', () {
      const join = JoinRequest(name: 'Конан', appVersion: 1);
      final joinJson = join.toJson();
      final joinRestored = JoinRequest.fromJson(joinJson);
      expect(joinRestored.name, 'Конан');
      expect(joinRestored.appVersion, 1);

      const rejoin = RejoinRequest(playerId: 'p1', token: 'tok123', lastSeq: 5);
      final rejoinJson = rejoin.toJson();
      final rejoinRestored = RejoinRequest.fromJson(rejoinJson);
      expect(rejoinRestored.playerId, 'p1');
      expect(rejoinRestored.token, 'tok123');
      expect(rejoinRestored.lastSeq, 5);
    });

    test('LevelRequest with reasons serialize and deserialize', () {
      const req = LevelRequest(
        reqId: 'r-1',
        delta: 1,
        reason: LevelReason.monsterKill(),
      );
      final jsonMap = req.toJson();
      final restored = LevelRequest.fromJson(jsonMap);
      expect(restored.reqId, 'r-1');
      expect(restored.delta, 1);
      expect(restored.reason.kind, ReasonKind.monsterKill);

      const customReq = LevelRequest(
        reqId: 'r-2',
        setValue: 10,
        reason: LevelReason.other('Проклятие потери уровня'),
      );
      final customRestored = LevelRequest.fromJson(customReq.toJson());
      expect(customRestored.setValue, 10);
      expect(customRestored.reason.kind, ReasonKind.other);
      expect(customRestored.reason.customText, 'Проклятие потери уровня');
    });

    test('SyncEvents serialize and deserialize accurately', () {
      final now = DateTime.now();

      final levelApplied = LevelApplied(
        seq: 1,
        eventId: 'ev-1',
        ts: now,
        targetPlayerId: 'p1',
        initiator: const HostInitiated(),
        delta: 2,
        prevLevel: 3,
        newLevel: 5,
        reason: const LevelReason.sell(),
      );
      final levelAppliedJson = levelApplied.toJson();
      final levelAppliedRestored =
          SyncEvent.fromJson(levelAppliedJson) as LevelApplied;
      expect(levelAppliedRestored.seq, 1);
      expect(levelAppliedRestored.newLevel, 5);
      expect(levelAppliedRestored.initiator is HostInitiated, isTrue);

      final levelUndone = LevelUndone(
        seq: 2,
        eventId: 'ev-2',
        ts: now,
        targetChangeId: 'ev-1',
        restoredLevel: 3,
      );
      final undoneRestored =
          SyncEvent.fromJson(levelUndone.toJson()) as LevelUndone;
      expect(undoneRestored.targetChangeId, 'ev-1');
      expect(undoneRestored.restoredLevel, 3);
    });

    test('SessionSnapshot full serialize and deserialize with Phase 1 fields', () {
      final now = DateTime.now();
      final snapshot = SessionSnapshot(
        sessionId: 's-100',
        name: 'Ночной турнир',
        protocolVersion: 1,
        hostPlayerId: 'host-1',
        settings: const SessionSettings(maxLevel: 22),
        seq: 3,
        players: const [
          Player(id: 'host-1', name: 'Ведущий', level: 5, gearPower: 12, ownerId: 'host-1'),
          Player(id: 'p-2', name: 'Эльф-Вор', level: 4, gearPower: 7),
        ],
        events: [
          PlayerJoined(
            seq: 1,
            eventId: 'e-1',
            ts: now,
            player: const Player(id: 'host-1', name: 'Ведущий'),
          ),
          HostChanged(
            seq: 2,
            eventId: 'e-2',
            ts: now,
            epoch: 1,
            newHostPlayerId: 'host-1',
            ips: const ['192.168.1.50'],
            port: 8787,
          ),
          SeatClaimed(
            seq: 3,
            eventId: 'e-3',
            ts: now,
            playerId: 'p-2',
          ),
        ],
        createdAt: now,
        updatedAt: now,
        epoch: 1,
        seats: const [
          Seat(playerId: 'host-1', token: 'tok-host'),
          Seat(playerId: 'p-2', token: 'tok-p2'),
        ],
        lastPort: 8787,
        roster: const [
          RosterEntry(playerId: 'host-1', ips: ['192.168.1.50'], port: 8787, rank: 0),
          RosterEntry(playerId: 'p-2', ips: ['192.168.1.55'], port: 8787, rank: 1),
        ],
      );

      final jsonStr = jsonEncode(snapshot.toJson());
      final decoded =
          SessionSnapshot.fromJson(jsonDecode(jsonStr) as Map<String, dynamic>);

      expect(decoded.sessionId, 's-100');
      expect(decoded.name, 'Ночной турнир');
      expect(decoded.settings.maxLevel, 22);
      expect(decoded.players.length, 2);
      expect(decoded.players[0].ownerId, 'host-1');
      expect(decoded.players[0].totalPower, 17);
      expect(decoded.events.length, 3);
      expect(decoded.epoch, 1);
      expect(decoded.seats.length, 2);
      expect(decoded.seats[0].token, 'tok-host');
      expect(decoded.lastPort, 8787);
      expect(decoded.roster.length, 2);
      expect(decoded.roster[1].rank, 1);
    });

    test('Player isOffline round-trips and defaults to false when omitted', () {
      const offlinePlayer = Player(
        id: 'off-1',
        name: 'Петя',
        level: 3,
        gearPower: 4,
        ownerId: 'host-1',
        isOffline: true,
      );
      final encodedOffline = offlinePlayer.toJson();
      expect(encodedOffline['isOffline'], isTrue);
      final decodedOffline = Player.fromJson(encodedOffline);
      expect(decodedOffline.isOffline, isTrue);
      expect(decodedOffline, offlinePlayer);

      const onlinePlayer = Player(id: 'on-1', name: 'Алиса');
      final encodedOnline = onlinePlayer.toJson();
      expect(encodedOnline.containsKey('isOffline'), isFalse);
      final decodedOnline = Player.fromJson(encodedOnline);
      expect(decodedOnline.isOffline, isFalse);
      expect(decodedOnline == offlinePlayer.copyWith(id: 'on-1', name: 'Алиса', level: 1, gearPower: 0, clearOwnerId: true), isFalse);

      const offlineSeat = ClaimableSeat(
        playerId: 'off-1',
        name: 'Петя',
        level: 3,
        gearPower: 4,
        isLocal: true,
        isOffline: true,
      );
      final decodedSeat = ClaimableSeat.fromJson(offlineSeat.toJson());
      expect(decodedSeat.isLocal, isTrue);
      expect(decodedSeat.isOffline, isTrue);

      final legacySeat = ClaimableSeat.fromJson(const {
        'playerId': 'loc-1',
        'name': 'Боря',
        'level': 2,
        'gearPower': 1,
        'isLocal': true,
      });
      expect(legacySeat.isOffline, isFalse);
    });
  });
}
