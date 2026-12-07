import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'mini_mqtt_client.dart';

class P2PSignaling {
  static const List<Map<String, dynamic>> defaultIceServers = [
    {'urls': 'stun:stun.chat.bilibili.com:3478'},
    {'urls': 'stun:stun.qq.com:3478'},
    {'urls': 'stun:stun.miwifi.com:3478'},
    {'urls': 'stun:stun.l.google.com:19302'},
  ];

  static const String defaultSignalingUrl = 'wss://broker.emqx.io:8084/mqtt';
  static const List<String> defaultSignalingUrls = [
    defaultSignalingUrl,
    'wss://broker-cn.emqx.io:8084/mqtt',
  ];

  static List<Map<String, dynamic>> buildIceServers({
    List<Map<String, dynamic>>? customIceServers,
  }) => [
    for (final server in [...defaultIceServers, ...?customIceServers])
      {
        ...server,
        if (server['urls'] case final List<dynamic> urls)
          'urls': List<dynamic>.of(urls),
      },
  ];

  final String roomCode;
  final String selfId;
  final List<String> _brokerUrls;
  final _clients = <String, MiniMqttClient>{};
  final _ready = <String>{};
  final _reconnectTimers = <String, Timer>{};
  String? _selectedBroker;

  String get brokerUrl =>
      _selectedBroker ??
      _brokerUrls.firstWhere(_ready.contains, orElse: () => _brokerUrls.first);

  String get _topicPrefix => 'wga/room/${Uri.encodeComponent(roomCode)}/';
  String _targetTopic(String kind, String id) =>
      '$kind/${Uri.encodeComponent(id)}';

  P2PSignaling({
    required this.roomCode,
    required this.selfId,
    String? brokerUrl,
    List<String> brokerUrls = defaultSignalingUrls,
  }) : _brokerUrls = brokerUrl != null && brokerUrl.trim().isNotEmpty
           ? [brokerUrl.trim()]
           : brokerUrls.isEmpty
           ? defaultSignalingUrls
           : brokerUrls.toSet().toList();

  Future<void> init({
    Function(Map<String, dynamic> data)? onJoin,
    Function(Map<String, dynamic> data)? onOffer,
    Function(Map<String, dynamic> data)? onAnswer,
    Function(Map<String, dynamic> data)? onIce,
    Function(Map<String, dynamic> data)? onRelay,
    Function(Map<String, dynamic> data)? onReady,
    void Function()? onBrokerReady,
    bool probeBrokers = false,
  }) async {
    disconnect();
    final handlers = {
      'join': ?onJoin,
      _targetTopic('offer', selfId): ?onOffer,
      _targetTopic('answer', selfId): ?onAnswer,
      _targetTopic('ice', selfId): ?onIce,
      _targetTopic('relay', selfId): ?onRelay,
      _targetTopic('ready', selfId): ?onReady,
    };
    final clients = {
      for (final url in _brokerUrls)
        url: MiniMqttClient(url, 'wga_${Random.secure().nextInt(1 << 30)}'),
    };
    _clients.addAll(clients);

    Future<void> connect(String url, MiniMqttClient client) async {
      await client.connect();
      await Future.wait(
        handlers.keys.map((topic) => client.subscribe('$_topicPrefix$topic')),
        eagerError: true,
      );
      if (!identical(_clients[url], client) || !client.isConnected) {
        throw StateError('信令连接已取消');
      }
      _ready.add(url);
      if (!probeBrokers) selectBroker(url);
      onBrokerReady?.call();
    }

    void scheduleReconnect(String url, MiniMqttClient client) {
      if (!identical(_clients[url], client)) return;
      _ready.remove(url);
      _reconnectTimers[url]?.cancel();
      _reconnectTimers[url] = Timer(const Duration(seconds: 1), () async {
        _reconnectTimers.remove(url);
        try {
          await connect(url, client);
        } catch (_) {
          client.disconnect();
          scheduleReconnect(url, client);
        }
      });
    }

    for (final entry in clients.entries) {
      final url = entry.key;
      final client = entry.value;
      client.onConnectionLost = () => scheduleReconnect(url, client);
      client.onMessage((message) {
        if (!_ready.contains(url) || !message.topic.startsWith(_topicPrefix)) {
          return;
        }
        final topic = message.topic.substring(_topicPrefix.length);
        final handler = handlers[topic];
        if (handler == null) return;
        try {
          final data = jsonDecode(message.payload) as Map<String, dynamic>;
          if (topic == 'join' && data['clientId'] == selfId) return;
          handler({...data, 'brokerUrl': url});
        } on FormatException {
          return;
        } on TypeError {
          return;
        }
      });
    }

    Object? lastError;
    if (probeBrokers) {
      final firstReady = Completer<void>();
      var pending = clients.length;
      for (final entry in clients.entries) {
        unawaited(() async {
          try {
            await connect(entry.key, entry.value);
            if (!firstReady.isCompleted) firstReady.complete();
          } catch (error) {
            lastError = error;
            entry.value.disconnect();
            scheduleReconnect(entry.key, entry.value);
          } finally {
            if (--pending == 0 && !firstReady.isCompleted) {
              firstReady.completeError(_connectionError(lastError));
            }
          }
        }());
      }
      try {
        await firstReady.future;
        return;
      } catch (_) {
        if (clients.entries.any((e) => identical(_clients[e.key], e.value))) {
          disconnect();
        }
        rethrow;
      }
    }

    for (final entry in clients.entries) {
      if (!identical(_clients[entry.key], entry.value)) {
        throw StateError('信令连接已取消');
      }
      try {
        await connect(entry.key, entry.value);
        return;
      } catch (error) {
        lastError = error;
        _removeBroker(entry.key, entry.value);
      }
    }
    throw _connectionError(lastError);
  }

  static StateError _connectionError(Object? error) =>
      StateError('无法连接信令服务器，请检查网络后重试 ($error)');

  /// Pin the room to the broker that delivered the host's response.
  bool selectBroker(String url) {
    if (_selectedBroker != null) return _selectedBroker == url;
    if (!_ready.contains(url)) return false;
    _selectedBroker = url;
    for (final entry in _clients.entries.toList()) {
      if (entry.key != url) _removeBroker(entry.key, entry.value);
    }
    return true;
  }

  void sendJoin(
    String playerName,
    String avatar, {
    String? attemptId,
    bool relay = false,
  }) {
    _publish('join', {
      'clientId': selfId,
      'playerName': playerName,
      'avatar': avatar,
      'attemptId': ?attemptId,
      if (relay) 'relay': true,
    });
  }

  void sendReady({
    required String targetId,
    required String attemptId,
    required bool relay,
  }) {
    _publish(_targetTopic('ready', targetId), {
      'fromHostId': selfId,
      'attemptId': attemptId,
      'relay': relay,
    });
  }

  void sendOffer({
    required String targetClientId,
    required dynamic sdp,
    String? attemptId,
    bool? relay,
  }) {
    _publish(_targetTopic('offer', targetClientId), {
      'sdp': sdp,
      'targetClientId': targetClientId,
      'fromHostId': selfId,
      'attemptId': ?attemptId,
      'relay': ?relay,
    });
  }

  void sendAnswer({
    required String targetHostId,
    required dynamic sdp,
    String? attemptId,
  }) {
    _publish(_targetTopic('answer', targetHostId), {
      'sdp': sdp,
      'clientId': selfId,
      'targetHostId': targetHostId,
      'attemptId': ?attemptId,
    });
  }

  void sendIce({
    required String targetId,
    required dynamic candidate,
    String? attemptId,
  }) {
    _publish(_targetTopic('ice', targetId), {
      'candidate': candidate,
      'targetId': targetId,
      'fromId': selfId,
      'attemptId': ?attemptId,
    });
  }

  void sendRelay({required String targetId, required String payloadJson}) {
    _publish(_targetTopic('relay', targetId), {
      'fromId': selfId,
      'targetId': targetId,
      'payloadJson': payloadJson,
    });
  }

  void _publish(String topic, Map<String, dynamic> payload) {
    final encoded = jsonEncode(payload);
    for (final url in _ready.toList()) {
      _clients[url]?.publish('$_topicPrefix$topic', encoded);
    }
  }

  void _removeBroker(String url, MiniMqttClient client) {
    if (identical(_clients[url], client)) {
      _clients.remove(url);
      _ready.remove(url);
      _reconnectTimers.remove(url)?.cancel();
    }
    client.disconnect();
  }

  void disconnect() {
    for (final entry in _clients.entries.toList()) {
      _removeBroker(entry.key, entry.value);
    }
    _selectedBroker = null;
  }
}
