import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_guess_assistant_flutter/controllers/game_controller.dart';
import 'package:word_guess_assistant_flutter/controllers/settings_controller.dart';
import 'package:word_guess_assistant_flutter/models/game_models.dart';
import 'package:word_guess_assistant_flutter/models/protocol_messages.dart';
import 'package:word_guess_assistant_flutter/network/p2p/mini_mqtt_client.dart';
import 'package:word_guess_assistant_flutter/network/p2p/p2p_signaling.dart';
import 'package:word_guess_assistant_flutter/network/p2p/webrtc_transport.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  signalingAndRelayTests();

  group('P2P Signaling, MQTT & Transport Security Tests', () {
    test('MiniMqttClient 初始化与 disconnect 幂等保护', () {
      final client = MiniMqttClient(
        'wss://broker.emqx.io:8084/mqtt',
        'test_agent_007',
      );
      expect(client.isConnected, isFalse);
      expect(client.clientId, 'test_agent_007');

      // 未连接状态下多次调用 disconnect 不应抛异常
      expect(() {
        client.disconnect();
        client.disconnect();
      }, returnsNormally);
    });

    test('MiniMqttClient 连接不可达节点时干净抛错且零未捕获异步异常', () async {
      final unhandledErrors = <Object>[];

      await runZonedGuarded(
        () async {
          final client = MiniMqttClient(
            'ws://127.0.0.1:1/mqtt',
            'test_fail_01',
          );
          Object? caught;
          try {
            await client.connect(timeout: const Duration(seconds: 2));
          } catch (e) {
            caught = e;
          }
          expect(caught, isNotNull);
          expect(client.isConnected, isFalse);

          // 失败后再次 disconnect 应安全幂等
          client.disconnect();
          await Future<void>.delayed(const Duration(milliseconds: 150));
        },
        (error, stack) {
          unhandledErrors.add(error);
        },
      );

      expect(unhandledErrors, isEmpty);
    });

    test('P2PSignaling 默认国际/国内 EMQX 节点顺序与自定义节点连接失败', () async {
      expect(
        P2PSignaling.defaultSignalingUrl,
        equals('wss://broker.emqx.io:8084/mqtt'),
      );
      expect(
        P2PSignaling.defaultSignalingUrls,
        equals(const [
          'wss://broker.emqx.io:8084/mqtt',
          'wss://broker-cn.emqx.io:8084/mqtt',
        ]),
      );

      final unhandledErrors = <Object>[];
      await runZonedGuarded(
        () async {
          final signaling = P2PSignaling(
            roomCode: '9999',
            selfId: 'test_peer',
            brokerUrl: 'ws://127.0.0.1:1/mqtt',
          );
          expect(signaling.brokerUrl, equals('ws://127.0.0.1:1/mqtt'));

          Object? caught;
          try {
            await signaling.init();
          } catch (e) {
            caught = e;
          }
          expect(caught, isA<StateError>());
          expect(caught.toString(), contains('无法连接信令服务器'));
          signaling.disconnect();
          await Future<void>.delayed(const Duration(milliseconds: 100));
        },
        (error, stack) {
          unhandledErrors.add(error);
        },
      );

      expect(unhandledErrors, isEmpty);
    });

    test('WebRtcP2PTransport 初始化状态与 disconnect 清理', () async {
      final transport = WebRtcP2PTransport(selfId: 'agent_p2p_01');
      expect(transport.selfId, 'agent_p2p_01');
      expect(transport.isHost, isFalse);
      expect(transport.isConnected, isFalse);
      await transport.disconnect();
      expect(transport.isConnected, isFalse);
    });

    test('RoomState holds and clears a transport link mode', () {
      const room = RoomState(
        selfPlayer: Player(id: 'test', name: 'Test', avatar: 'fox.svg'),
      );
      expect(room.transportLinkMode, '');
      final relayRoom = room.copyWith(transportLinkMode: 'relay');
      expect(relayRoom.copyWith(currentRound: 2).transportLinkMode, 'relay');
      expect(relayRoom.copyWith(transportLinkMode: '').transportLinkMode, '');
    });

    test('GameMessage join 构造函数正确封包', () {
      final joinMsg = GameMessage.join(
        playerId: 'agent_test_99',
        playerName: '幽灵特工',
        avatar: 'characters/detective.svg',
      );

      expect(joinMsg.type, GameMessageType.joinReq);
      expect(joinMsg.payload['player_id'], 'agent_test_99');
      expect(joinMsg.payload['player_name'], '幽灵特工');
      expect(joinMsg.payload['avatar'], 'characters/detective.svg');

      final jsonStr = joinMsg.toJson();
      final decoded = GameMessage.fromJson(jsonStr);
      expect(decoded.payload['player_name'], '幽灵特工');
    });

    test('GameMessage identity 构造函数与脱敏验证', () {
      final idMsg = GameMessage.identity(role: 'AGENT', word: '可乐', hint: '');

      expect(idMsg.type, GameMessageType.identity);
      expect(idMsg.payload['role'], 'AGENT');
      expect(idMsg.payload['word'], '可乐');
    });
  });
}

Future<void> _waitFor(bool Function() condition) async {
  final timer = Stopwatch()..start();
  while (!condition()) {
    if (timer.elapsed > const Duration(seconds: 4)) {
      throw TimeoutException('Condition did not become true');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

class _Broker {
  _Broker(this.server);

  final HttpServer server;
  final subscriptions = <WebSocket, Set<String>>{};
  final publishes = <MqttMessage>[];
  int connections = 0;
  bool rejectSubscriptions = false;

  String get url => 'ws://127.0.0.1:${server.port}/mqtt';

  static Future<_Broker> start() async {
    final broker = _Broker(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    broker.server.listen(broker._accept);
    addTearDown(broker.close);
    return broker;
  }

  Future<void> _accept(HttpRequest request) async {
    final socket = await WebSocketTransformer.upgrade(
      request,
      protocolSelector: (protocols) => protocols.single,
    );
    connections++;
    subscriptions[socket] = {};
    socket.listen(
      (raw) => _handlePacket(socket, raw as List<int>),
      onDone: () => subscriptions.remove(socket),
    );
  }

  void _handlePacket(WebSocket socket, List<int> packet) {
    var offset = 1;
    while (packet[offset++] & 0x80 != 0) {}
    switch (packet.first >> 4) {
      case 1:
        socket.add([0x20, 0x02, 0x00]);
        socket.add([0x00]);
        break;
      case 8:
        final length = packet[offset + 2] * 256 + packet[offset + 3];
        final topic = utf8.decode(
          packet.sublist(offset + 4, offset + 4 + length),
        );
        if (!rejectSubscriptions) subscriptions[socket]!.add(topic);
        socket.add([
          0x90,
          0x03,
          packet[offset],
          packet[offset + 1],
          rejectSubscriptions ? 0x80 : 0x00,
        ]);
        break;
      case 3:
        final length = packet[offset] * 256 + packet[offset + 1];
        final end = offset + 2 + length;
        final topic = utf8.decode(packet.sublist(offset + 2, end));
        publishes.add(
          MqttMessage(topic: topic, payload: utf8.decode(packet.sublist(end))),
        );
        for (final entry in subscriptions.entries.toList()) {
          if (entry.value.contains(topic) &&
              entry.key.readyState == WebSocket.open) {
            try {
              entry.key.add(packet);
            } catch (_) {}
          }
        }
        break;
      case 12:
        socket.add([0xd0, 0x00]);
        break;
    }
  }

  bool saw(String topicSuffix) =>
      publishes.any((message) => message.topic.endsWith(topicSuffix));

  Future<void> dropConnections() async {
    await Future.wait(
      subscriptions.keys.toList().map((socket) => socket.close()),
    );
  }

  Future<void> close() async {
    await dropConnections();
    await server.close(force: true);
  }
}

/// Drives the real Flutter WebRTC Dart wrappers without requiring native ICE.
class _RtcPlatform {
  _RtcPlatform() {
    messenger.setMockMethodCallHandler(_methods, _handle);
    addTearDown(() {
      messenger.setMockMethodCallHandler(_methods, null);
      for (final name in _eventChannels) {
        messenger.setMockMethodCallHandler(MethodChannel(name), null);
      }
    });
  }

  static const _methods = MethodChannel('FlutterWebRTC.Method');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final configurations = <Map<dynamic, dynamic>>[];
  final calls = <MethodCall>[];
  final _eventChannels = <String>[];

  Future<Object?> _handle(MethodCall call) async {
    calls.add(call);
    switch (call.method) {
      case 'createPeerConnection':
        final id = 'pc${configurations.length}';
        configurations.add(call.arguments['configuration'] as Map);
        _mockEventChannel('FlutterWebRTC/peerConnectionEvent$id');
        _mockEventChannel('FlutterWebRTC/dataChannelEvent${id}dc');
        return {'peerConnectionId': id};
      case 'createDataChannel':
        return {'id': 1, 'flutterId': 'dc'};
      case 'createOffer':
        return {'type': 'offer', 'sdp': 'test-offer'};
      case 'createAnswer':
        return {'type': 'answer', 'sdp': 'test-answer'};
      default:
        return null;
    }
  }

  void _mockEventChannel(String name) {
    _eventChannels.add(name);
    messenger.setMockMethodCallHandler(MethodChannel(name), (_) async => null);
  }

  Future<void> _event(String channel, Map<String, Object> event) =>
      messenger.handlePlatformMessage(
        channel,
        const StandardMethodCodec().encodeSuccessEnvelope(event),
        (_) {},
      );

  Future<void> peerState(String id, String state, {bool ice = false}) =>
      _event('FlutterWebRTC/peerConnectionEvent$id', {
        'event': ice ? 'iceConnectionState' : 'peerConnectionState',
        'state': state,
      });

  Future<void> openHostChannel(String id) => _event(
    'FlutterWebRTC/dataChannelEvent${id}dc',
    {'event': 'dataChannelStateChanged', 'id': 1, 'state': 'open'},
  );

  Future<void> openClientChannel(String id) =>
      _event('FlutterWebRTC/peerConnectionEvent$id', {
        'event': 'didOpenDataChannel',
        'id': 1,
        'label': 'game_data',
        'flutterId': 'dc',
      });

  Iterable<Map<dynamic, dynamic>> get dataSends => calls
      .where((call) => call.method == 'dataChannelSend')
      .map((call) => call.arguments as Map);
}

WebRtcP2PTransport _transport(
  _Broker broker,
  String id, {
  bool relay = true,
  Duration handshake = const Duration(seconds: 3),
  Duration grace = const Duration(milliseconds: 200),
}) {
  final transport = WebRtcP2PTransport(
    selfId: id,
    signalingBrokerUrl: broker.url,
    enableRelayFallback: relay,
    p2pHandshakeTimeout: handshake,
    disconnectGracePeriod: grace,
  );
  addTearDown(transport.disconnect);
  return transport;
}

Future<void> _join(WebRtcP2PTransport client) => client.joinRoom(
  '4242',
  playerId: client.selfId,
  playerName: 'Client',
  avatar: 'animals/fox.svg',
);

void signalingAndRelayTests() {
  test(
    'ICE servers merge defaults with independent custom TURN and STUN entries',
    () {
      const settings = P2pSettings(
        turnUrl:
            ' turns:turn.example:443?transport=tcp; stun:stun.example:3478 ',
        turnUsername: ' user ',
        turnCredential: ' password ',
      );
      final custom = settings.buildCustomIceServers();
      custom.add({
        'urls': ['stun:one.example', 'stun:two.example'],
      });
      final merged = P2PSignaling.buildIceServers(customIceServers: custom);
      expect(
        merged.take(P2PSignaling.defaultIceServers.length),
        P2PSignaling.defaultIceServers,
      );
      expect(
        merged,
        contains(equals({
          'urls': 'turns:turn.example:443?transport=tcp',
          'username': 'user',
          'credential': 'password',
        })),
      );
      expect(
        merged.any((entry) => entry['urls'] == 'stun:stun.example:3478'),
        isTrue,
      );
      (merged.last['urls'] as List).clear();
      expect(custom.last['urls'], hasLength(2));
      expect(P2PSignaling.buildIceServers(), P2PSignaling.defaultIceServers);
    },
  );

  test(
    'MQTT rejects a failed SUBACK and accepts split CONNACK packets',
    () async {
      final broker = await _Broker.start();
      final client = MiniMqttClient(broker.url);
      addTearDown(client.disconnect);
      await client.connect();
      expect(client.isConnected, isTrue);
      broker.rejectSubscriptions = true;
      await expectLater(client.subscribe('test/topic'), throwsStateError);
      broker.rejectSubscriptions = false;
      await client.subscribe('test/topic');
      expect(broker.subscriptions.values.single, {'test/topic'});
    },
  );

  test(
    'host chooses the first available broker and clients probe both islands',
    () async {
      final first = await _Broker.start();
      final second = await _Broker.start();
      final orderedHost = P2PSignaling(
        roomCode: 'ordering',
        selfId: 'host',
        brokerUrls: [first.url, second.url],
      );
      addTearDown(orderedHost.disconnect);
      await orderedHost.init(onJoin: (_) {});
      expect(orderedHost.brokerUrl, first.url);
      expect(second.connections, 0);

      final host = P2PSignaling(
        roomCode: 'islands',
        selfId: 'host',
        brokerUrl: second.url,
      );
      final client = P2PSignaling(
        roomCode: 'islands',
        selfId: 'client',
        brokerUrls: [first.url, second.url],
      );
      addTearDown(host.disconnect);
      addTearDown(client.disconnect);
      await host.init(
        onJoin: (data) {
          host.sendReady(
            targetId: data['clientId'] as String,
            attemptId: 'session',
            relay: true,
          );
        },
      );
      final found = Completer<Map<String, dynamic>>();
      var readyBrokers = 0;
      await client.init(
        probeBrokers: true,
        onBrokerReady: () => readyBrokers++,
        onReady: (data) {
          if (!found.isCompleted) found.complete(data);
        },
      );
      await _waitFor(
        () =>
            readyBrokers == 2 &&
            first.subscriptions.length == 2 &&
            second.subscriptions.length == 2,
      );
      await _waitFor(() {
        if (found.isCompleted) return true;
        client.sendJoin('Client', 'fox');
        return false;
      });
      final response = await found.future;
      expect(response['fromHostId'], 'host');
      expect(client.selectBroker(response['brokerUrl'] as String), isTrue);
      expect(client.brokerUrl, second.url);
      expect(first.saw('/islands/join'), isTrue);
      expect(second.saw('/islands/join'), isTrue);
      await _waitFor(() => first.subscriptions.length == 1);
    },
  );

  test('signaling reconnects on its selected broker and restores targeted subscriptions', () async {
    final broker = await _Broker.start();
    final host = P2PSignaling(
      roomCode: 'restore',
      selfId: 'host',
      brokerUrl: broker.url,
    );
    final peer = P2PSignaling(
      roomCode: 'restore',
      selfId: 'peer',
      brokerUrl: broker.url,
    );
    addTearDown(host.disconnect);
    addTearDown(peer.disconnect);
    var ready = 0;
    final delivered = <Map<String, dynamic>>[];
    await host.init(onRelay: delivered.add, onBrokerReady: () => ready++);
    await peer.init(onBrokerReady: () => ready++);
    peer.sendRelay(targetId: 'someone-else', payloadJson: '{}');
    peer.sendRelay(targetId: 'host', payloadJson: '{"first":true}');
    await _waitFor(() => delivered.length == 1);
    expect(delivered.single['fromId'], 'peer');
    await broker.dropConnections();
    await _waitFor(() => ready == 4);
    expect(host.brokerUrl, broker.url);
    expect(broker.subscriptions.values.expand((topics) => topics), [
      'wga/room/restore/relay/host',
    ]);
    peer.sendRelay(targetId: 'host', payloadJson: '{"second":true}');
    await _waitFor(() => delivered.length == 2);
    expect(delivered.last['payloadJson'], '{"second":true}');
    host.disconnect();
    peer.disconnect();
    await _waitFor(() => broker.subscriptions.isEmpty);
    expect(broker.connections, 4);
  });

  test(
    'join waits for the DataChannel and host allows transient disconnects',
    () async {
      final broker = await _Broker.start();
      final rtc = _RtcPlatform();
      final host = _transport(broker, 'host', relay: false);
      final client = _transport(broker, 'client', relay: false);
      final joined = <String>[];
      final left = <String>[];
      addTearDown(host.onPeerJoined.listen(joined.add).cancel);
      addTearDown(host.onPeerLeft.listen(left.add).cancel);
      await host.hostRoom('4242');
      var completed = false;
      final joining = _join(client).then((_) => completed = true);
      joining.ignore();
      await _waitFor(() => broker.saw('/answer/host'));
      expect(completed, isFalse);
      expect(client.isConnected, isFalse);
      await rtc.peerState('pc1', 'connected');
      expect(completed, isFalse);
      await rtc.openHostChannel('pc0');
      await rtc.openClientChannel('pc1');
      await joining;
      await _waitFor(() => joined.isNotEmpty);
      expect(joined, ['client']);
      expect(client.isConnected, isTrue);
      expect(client.transportLinkMode, 'p2p');
      expect(
        GameMessage.fromJson(rtc.dataSends.single['data'] as String).type,
        GameMessageType.joinReq,
      );

      await rtc.peerState('pc0', 'disconnected');
      expect(left, isEmpty);
      await rtc.peerState('pc0', 'connected');
      await Future<void>.delayed(const Duration(milliseconds: 240));
      expect(left, isEmpty);
      await rtc.peerState('pc0', 'disconnected', ice: true);
      expect(left, isEmpty);
      await _waitFor(() => left.isNotEmpty);
      expect(left, ['client']);
      await rtc.peerState('pc1', 'failed');
      expect(client.isConnected, isFalse);
    },
  );

  test(
    'channel timeout fails and cleans up when relay fallback is disabled',
    () async {
      final broker = await _Broker.start();
      _RtcPlatform();
      final host = _transport(broker, 'host');
      final client = _transport(
        broker,
        'client',
        relay: false,
        handshake: const Duration(milliseconds: 160),
      );
      await host.hostRoom('4242');
      await expectLater(_join(client), throwsA(isA<TimeoutException>()));
      expect(broker.saw('/offer/client'), isTrue);
      expect(broker.saw('/relay/host'), isFalse);
      expect(client.isConnected, isFalse);
      expect(client.hostId, isNull);
      expect(client.roomId, isNull);
    },
  );

  test(
    'disconnect interrupts an in-flight join and releases its channel',
    () async {
      final broker = await _Broker.start();
      final rtc = _RtcPlatform();
      final host = _transport(broker, 'host');
      final client = _transport(broker, 'client');
      await host.hostRoom('4242');
      final joining = expectLater(_join(client), throwsStateError);
      await _waitFor(() => broker.saw('/answer/host'));
      await client.disconnect();
      await joining;
      await rtc.openClientChannel('pc1');
      expect(client.isConnected, isFalse);
      expect(client.hostId, isNull);
      expect(rtc.dataSends, isEmpty);
    },
  );

  test('channel timeout relays targeted and broadcast messages alongside direct peers', () async {
    final broker = await _Broker.start();
    final rtc = _RtcPlatform();
    final host = _transport(broker, 'host');
    final client = _transport(
      broker,
      'client',
      handshake: const Duration(milliseconds: 170),
    );
    final hostModes = <String>[];
    final clientModes = <String>[];
    final inbound = <GameMessage>[];
    final received = <GameMessage>[];
    addTearDown(host.onTransportModeChanged.listen(hostModes.add).cancel);
    addTearDown(client.onTransportModeChanged.listen(clientModes.add).cancel);
    addTearDown(host.onMessage.listen(inbound.add).cancel);
    addTearDown(client.onMessage.listen(received.add).cancel);
    await host.hostRoom('4242');
    await _join(client);
    await _waitFor(() => inbound.isNotEmpty);
    expect(inbound.single.type, GameMessageType.joinReq);
    expect(client.isConnected, isTrue);
    expect(hostModes, ['relay']);
    expect(clientModes, ['relay']);

    final direct = _transport(broker, 'direct');
    final joiningDirect = _join(direct);
    joiningDirect.ignore();
    await _waitFor(
      () => broker.saw('/offer/direct') && rtc.configurations.length == 4,
    );
    await _waitFor(
      () =>
          broker.publishes
              .where((message) => message.topic.endsWith('/answer/host'))
              .length ==
          2,
    );
    await rtc.openHostChannel('pc2');
    await rtc.openClientChannel('pc3');
    await joiningDirect;

    await client.sendToHost(
      GameMessage.vote(voterId: 'forged-id', targetId: 'other'),
    );
    await client.sendToHost(
      GameMessage.vote(voterId: 'client', targetId: 'other'),
    );
    await _waitFor(() => inbound.length == 2);
    expect(inbound.last.payload['voter_id'], 'client');

    await host.sendToPeer(
      'client',
      GameMessage.identity(role: 'AGENT', word: '可乐', hint: ''),
    );
    await host.broadcast(GameMessage.chat(senderId: 'host', text: 'hello'));
    await _waitFor(() => received.length == 2);
    expect(received.map((message) => message.type), [
      GameMessageType.identity,
      GameMessageType.chat,
    ]);
    final directMessages = rtc.dataSends
        .where((args) => args['peerConnectionId'] == 'pc2')
        .map((args) => GameMessage.fromJson(args['data'] as String).type);
    expect(directMessages, [GameMessageType.chat]);
    await client.disconnect();
    await _waitFor(() => host.transportLinkMode == 'p2p');
    expect(hostModes, ['relay', 'p2p']);
    expect(direct.isConnected, isTrue);
  });

  test(
    'client ICE failure switches an established peer without a second join',
    () async {
      final broker = await _Broker.start();
      final rtc = _RtcPlatform();
      final host = _transport(broker, 'host');
      final client = _transport(broker, 'client');
      final joined = <String>[];
      final left = <String>[];
      final inbound = <GameMessage>[];
      addTearDown(host.onPeerJoined.listen(joined.add).cancel);
      addTearDown(host.onPeerLeft.listen(left.add).cancel);
      addTearDown(host.onMessage.listen(inbound.add).cancel);
      await host.hostRoom('4242');
      final joining = _join(client);
      joining.ignore();
      await _waitFor(() => broker.saw('/answer/host'));
      await rtc.openHostChannel('pc0');
      await rtc.openClientChannel('pc1');
      await joining;
      await rtc.peerState('pc1', 'failed', ice: true);
      await _waitFor(() => client.transportLinkMode == 'relay');
      await client.sendToHost(
        GameMessage.chat(senderId: 'client', text: 'still here'),
      );
      await _waitFor(() => inbound.isNotEmpty);
      expect(inbound.single.type, GameMessageType.chat);
      expect(joined, ['client']);
      expect(left, isEmpty);
    },
  );

  test(
    'controller uses persisted or explicit P2P settings and tracks relay mode',
    () async {
      final broker = await _Broker.start();
      final rtc = _RtcPlatform();
      SharedPreferences.setMockInitialValues({
        'wga_player_id': 'host',
        P2pSettingsController.prefKeySignalingUrl: broker.url,
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final host = container.read(gameControllerProvider.notifier);
      await host.createRoom(mode: 'p2p', customRoomId: '4242');
      expect(host.state.isInRoom, isTrue);
      expect(host.state.transportLinkMode, 'p2p');

      SharedPreferences.setMockInitialValues({'wga_player_id': 'client'});
      final client = GameController();
      addTearDown(client.dispose);
      await _waitFor(() => client.state.selfPlayer.id == 'client');
      final joining = client.joinRoom(
        mode: 'p2p',
        roomId: '4242',
        p2pSettings: P2pSettings(
          signalingUrl: broker.url,
          turnUrl: 'turns:turn.example:443?transport=tcp',
          turnUsername: 'user',
          turnCredential: 'password',
        ),
      );
      joining.ignore();
      await _waitFor(() => broker.saw('/answer/host'));
      expect(
        rtc.configurations.last['iceServers'],
        contains(equals({
          'urls': 'turns:turn.example:443?transport=tcp',
          'username': 'user',
          'credential': 'password',
        })),
      );
      await rtc.peerState('pc1', 'failed', ice: true);
      await joining;
      await _waitFor(() => client.state.players.length == 2);
      expect(client.state.isConnecting, isFalse);
      expect(client.state.transportLinkMode, 'relay');
      expect(host.state.transportLinkMode, 'relay');
      await client.leaveRoom();
      expect(client.state.transportLinkMode, '');
      expect(client.state.currentRound, 1);
      expect(client.state.selfPlayer.isAlive, isTrue);
      await _waitFor(() => host.state.transportLinkMode == 'p2p');
      await host.leaveRoom();
      expect(host.state.transportLinkMode, '');
    },
  );
}
