import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../models/protocol_messages.dart';
import '../game_transport.dart';
import 'p2p_signaling.dart';

/// Star topology with a WebRTC data channel or an MQTT relay per peer.
class WebRtcP2PTransport implements GameTransport {
  WebRtcP2PTransport({
    required this.selfId,
    this.signalingBrokerUrl,
    this.customIceServers,
    this.enableRelayFallback = true,
    this.p2pHandshakeTimeout = const Duration(seconds: 6),
    this.disconnectGracePeriod = const Duration(seconds: 6),
  });

  final String selfId;
  final String? signalingBrokerUrl;
  final List<Map<String, dynamic>>? customIceServers;
  final bool enableRelayFallback;
  final Duration p2pHandshakeTimeout;
  final Duration disconnectGracePeriod;

  static const _discoveryTimeout = Duration(seconds: 15);
  static const _relayTimeout = Duration(seconds: 8);
  static const _retryInterval = Duration(seconds: 1);
  static const _heartbeatInterval = Duration(seconds: 5);
  static const _relayIdleTimeout = Duration(seconds: 45);

  bool _isHost = false;
  bool _isConnected = false;
  String? _roomId;
  String _transportLinkMode = 'p2p';

  P2PSignaling? _signaling;
  final _peers = <String, _PeerLink>{};
  _PeerLink? _hostLink;
  GameMessage? _joinMessage;
  String? _joinAttemptId;
  Completer<void>? _joinCompleter;
  Timer? _joinRetry;
  Timer? _joinDeadline;
  Timer? _relayHeartbeat;
  bool _relayRequested = false;

  final _messages = StreamController<GameMessage>.broadcast();
  final _peerJoined = StreamController<String>.broadcast();
  final _peerLeft = StreamController<String>.broadcast();
  final _modeChanges = StreamController<String>.broadcast();

  @override
  bool get isHost => _isHost;

  @override
  bool get isConnected => _isConnected;

  String? get roomId => _roomId;
  String? get hostId => _hostLink?.id;
  String get transportLinkMode => _transportLinkMode;
  Stream<String> get onTransportModeChanged => _modeChanges.stream;

  @override
  Stream<GameMessage> get onMessage => _messages.stream;

  @override
  Stream<String> get onPeerJoined => _peerJoined.stream;

  @override
  Stream<String> get onPeerLeft => _peerLeft.stream;

  Map<String, dynamic> get _rtcConfig => {
    'iceServers': P2PSignaling.buildIceServers(
      customIceServers: customIceServers,
    ),
    'sdpSemantics': 'unified-plan',
  };

  @override
  Future<void> hostRoom(String roomId, {int? port}) async {
    if (_signaling != null) await disconnect();
    _isHost = true;
    _roomId = roomId;

    final signaling = P2PSignaling(
      roomCode: roomId,
      selfId: selfId,
      brokerUrl: signalingBrokerUrl,
    );
    _signaling = signaling;
    try {
      await signaling.init(
        onJoin: _handleClientJoin,
        onAnswer: (data) => unawaited(_handleClientAnswer(data)),
        onIce: _handleRemoteIce,
        onRelay: enableRelayFallback ? _handleRelay : null,
      );
      if (!identical(_signaling, signaling)) {
        throw StateError('创建房间已取消');
      }
      _isConnected = true;
    } catch (_) {
      if (identical(_signaling, signaling)) await disconnect();
      rethrow;
    }
  }

  @override
  Future<void> joinRoom(
    String roomId, {
    String? host,
    int? port,
    required String playerId,
    required String playerName,
    required String avatar,
  }) async {
    if (_signaling != null) await disconnect();
    _isHost = false;
    _roomId = roomId;
    _joinMessage = GameMessage.join(
      playerId: playerId,
      playerName: playerName,
      avatar: avatar,
    );
    final random = Random.secure();
    _joinAttemptId = List.generate(
      4,
      (_) => random.nextInt(1 << 30),
    ).map((value) => value.toRadixString(16).padLeft(8, '0')).join();

    final signaling = P2PSignaling(
      roomCode: roomId,
      selfId: playerId,
      brokerUrl: signalingBrokerUrl,
    );
    _signaling = signaling;
    final joined = Completer<void>();
    _joinCompleter = joined;
    joined.future.ignore();
    try {
      await signaling.init(
        onReady: _handleHostReady,
        onOffer: (data) => unawaited(_handleHostOffer(data)),
        onIce: _handleRemoteIce,
        onRelay: enableRelayFallback ? _handleRelay : null,
        onBrokerReady: _sendJoinOrRelayRequest,
        probeBrokers: true,
      );
      if (!identical(_signaling, signaling)) {
        throw StateError('加入房间已取消');
      }

      if (_hostLink == null) {
        _joinDeadline = Timer(_discoveryTimeout, () {
          _failClient(TimeoutException('未收到房主响应'));
        });
      }
      if (_joinCompleter != null) _startJoinRetry();
      await joined.future;
    } catch (_) {
      if (identical(_signaling, signaling)) await disconnect();
      rethrow;
    }
  }

  void _sendJoinOrRelayRequest() {
    final host = _hostLink;
    if (_relayRequested && host != null) {
      _sendRelay(host, 'request');
    } else if (_joinCompleter != null && !_isConnected) {
      final player = _joinMessage!.payload;
      _signaling?.sendJoin(
        player['player_name'] as String,
        player['avatar'] as String,
        attemptId: _joinAttemptId,
        relay: enableRelayFallback,
      );
    }
  }

  void _startJoinRetry() {
    _joinRetry ??= Timer.periodic(
      _retryInterval,
      (_) => _sendJoinOrRelayRequest(),
    );
  }

  void _stopJoinTimers() {
    _joinRetry?.cancel();
    _joinRetry = null;
    _joinDeadline?.cancel();
    _joinDeadline = null;
  }

  bool _isCurrent(_PeerLink link) =>
      identical(_isHost ? _peers[link.id] : _hostLink, link);

  void _handleClientJoin(Map<String, dynamic> data) {
    final clientId = data['clientId'];
    final attemptId = data['attemptId'] as String?;
    if (clientId is! String || clientId.isEmpty || clientId == selfId) return;

    var link = _peers[clientId];
    if (link == null || link.attemptId != attemptId) {
      final previous = link;
      link = _PeerLink(
        clientId,
        attemptId,
        supportsRelay: data['relay'] == true,
      );
      _peers[clientId] = link;
      if (previous != null) {
        previous.expiry?.cancel();
        unawaited(_closeRtc(previous));
        _refreshHostMode();
      }
      final timeout = _discoveryTimeout + p2pHandshakeTimeout + _relayTimeout;
      final pending = link;
      link.expiry = Timer(timeout, () => _removePeer(pending));
      unawaited(_createOffer(link));
    }

    if (attemptId != null) {
      _signaling?.sendReady(
        targetId: clientId,
        attemptId: attemptId,
        relay: enableRelayFallback,
      );
    }
    _sendDescription(link);
  }

  Future<void> _createOffer(_PeerLink link) async {
    try {
      final pc = await _createConnection(link);
      if (pc == null) return;
      final channel = await pc.createDataChannel(
        'game_data',
        RTCDataChannelInit()..ordered = true,
      );
      if (!identical(link.connection, pc)) {
        await channel.close();
        return;
      }
      _attachChannel(link, channel);
      final offer = await pc.createOffer();
      await pc.setLocalDescription(offer);
      if (!identical(link.connection, pc)) return;
      link.localDescription = offer;
      _sendDescription(link);
    } catch (_) {
      if (_isCurrent(link) && !link.relay) _rtcFailed(link);
    }
  }

  Future<void> _handleClientAnswer(Map<String, dynamic> data) async {
    final link = _peers[data['clientId']];
    final pc = link?.connection;
    final answer = _readDescription(data['sdp'], 'answer');
    if (link == null ||
        pc == null ||
        answer == null ||
        data['attemptId'] != link.attemptId ||
        link.settingRemoteDescription) {
      return;
    }
    try {
      await _setRemoteDescription(link, pc, answer);
    } catch (_) {
      if (identical(link.connection, pc)) _rtcFailed(link);
    }
  }

  _PeerLink? _selectHost(
    Map<String, dynamic> data, {
    bool legacyOffer = false,
  }) {
    final id = data['fromHostId'];
    final attemptId = data['attemptId'];
    final broker = data['brokerUrl'];
    if (id is! String ||
        id.isEmpty ||
        id == _signaling?.selfId ||
        broker is! String ||
        (attemptId != _joinAttemptId && !(legacyOffer && attemptId == null))) {
      return null;
    }
    final existing = _hostLink;
    if (existing != null) {
      if (existing.id == id && existing.attemptId == attemptId) {
        if (data['relay'] == true) {
          existing.supportsRelay = true;
        }
        return existing;
      }
      return null;
    }
    if (_signaling?.selectBroker(broker) != true) return null;

    final link = _PeerLink(
      id,
      attemptId as String?,
      supportsRelay: data['relay'] == true,
    );
    _hostLink = link;
    _joinDeadline?.cancel();
    _joinDeadline = Timer(p2pHandshakeTimeout, () => _requestRelay(link));
    return link;
  }

  void _handleHostReady(Map<String, dynamic> data) {
    if (_joinCompleter != null) _selectHost(data);
  }

  Future<void> _handleHostOffer(Map<String, dynamic> data) async {
    if (_joinCompleter == null || _relayRequested) return;
    final offer = _readDescription(data['sdp'], 'offer');
    if (offer == null) return;
    final link = _selectHost(data, legacyOffer: true);
    if (link == null || link.rtcStopped) return;
    if (link.negotiationStarted) {
      _sendDescription(link);
      return;
    }
    link.negotiationStarted = true;

    try {
      final pc = await _createConnection(link);
      if (pc == null) return;
      pc.onDataChannel = (channel) {
        if (identical(link.connection, pc) && link.channel == null) {
          _attachChannel(link, channel);
        } else {
          unawaited(_ignoreRtcError(channel.close));
        }
      };
      await _setRemoteDescription(link, pc, offer);
      if (!identical(link.connection, pc)) return;
      final answer = await pc.createAnswer();
      await pc.setLocalDescription(answer);
      if (!identical(link.connection, pc)) return;
      link.localDescription = answer;
      _sendDescription(link);
    } catch (_) {
      if (_isCurrent(link) && !link.relay && !_relayRequested) {
        _rtcFailed(link);
      }
    }
  }

  static RTCSessionDescription? _readDescription(dynamic data, String type) {
    if (data is! Map<String, dynamic> ||
        data['type'] != type ||
        data['sdp'] is! String ||
        (data['sdp'] as String).isEmpty) {
      return null;
    }
    return RTCSessionDescription(data['sdp'] as String, type);
  }

  Future<RTCPeerConnection?> _createConnection(_PeerLink link) async {
    final pc = await createPeerConnection(_rtcConfig);
    if (!_isCurrent(link) || link.rtcStopped) {
      await _disposeConnection(pc);
      return null;
    }
    link.connection = pc;
    pc.onIceCandidate = (candidate) {
      if (!identical(link.connection, pc) || candidate.candidate == null) {
        return;
      }
      link.localCandidates.add(candidate);
      if (link.localDescription != null) _sendIce(link, candidate);
    };
    pc.onConnectionState = (state) {
      if (!identical(link.connection, pc)) return;
      switch (state) {
        case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
          link.connectionDisconnected = false;
          _updateDisconnectGrace(link);
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
          link.connectionDisconnected = true;
          _updateDisconnectGrace(link);
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
        case RTCPeerConnectionState.RTCPeerConnectionStateClosed:
          _rtcFailed(link);
          break;
        default:
          break;
      }
    };
    pc.onIceConnectionState = (state) {
      if (!identical(link.connection, pc)) return;
      switch (state) {
        case RTCIceConnectionState.RTCIceConnectionStateConnected:
        case RTCIceConnectionState.RTCIceConnectionStateCompleted:
          link.iceDisconnected = false;
          _updateDisconnectGrace(link);
          break;
        case RTCIceConnectionState.RTCIceConnectionStateDisconnected:
          link.iceDisconnected = true;
          _updateDisconnectGrace(link);
          break;
        case RTCIceConnectionState.RTCIceConnectionStateFailed:
        case RTCIceConnectionState.RTCIceConnectionStateClosed:
          _rtcFailed(link);
          break;
        default:
          break;
      }
    };
    return pc;
  }

  void _sendDescription(_PeerLink link) {
    final description = link.localDescription;
    if (description == null || link.rtcStopped) return;
    final sdp = {'type': description.type, 'sdp': description.sdp};
    if (_isHost) {
      _signaling?.sendOffer(
        targetClientId: link.id,
        sdp: sdp,
        attemptId: link.attemptId,
        relay: enableRelayFallback,
      );
    } else {
      _signaling?.sendAnswer(
        targetHostId: link.id,
        sdp: sdp,
        attemptId: link.attemptId,
      );
    }
    for (final candidate in link.localCandidates) {
      _sendIce(link, candidate);
    }
  }

  void _sendIce(_PeerLink link, RTCIceCandidate candidate) {
    _signaling?.sendIce(
      targetId: link.id,
      candidate: candidate.toMap(),
      attemptId: link.attemptId,
    );
  }

  Future<void> _setRemoteDescription(
    _PeerLink link,
    RTCPeerConnection pc,
    RTCSessionDescription description,
  ) async {
    link.settingRemoteDescription = true;
    await pc.setRemoteDescription(description);
    if (!identical(link.connection, pc)) return;
    link.hasRemoteDescription = true;
    final pending = link.pendingCandidates.toList();
    link.pendingCandidates.clear();
    for (final candidate in pending) {
      if (!identical(link.connection, pc)) return;
      await _ignoreRtcError(() => pc.addCandidate(candidate));
    }
  }

  void _handleRemoteIce(Map<String, dynamic> data) {
    final link = _isHost ? _peers[data['fromId']] : _hostLink;
    final candidate = data['candidate'];
    if (link == null ||
        link.rtcStopped ||
        data['fromId'] != link.id ||
        data['attemptId'] != link.attemptId ||
        candidate is! Map<String, dynamic> ||
        candidate['candidate'] is! String) {
      return;
    }
    final text = candidate['candidate'] as String;
    final mid = candidate['sdpMid'] as String?;
    final index = candidate['sdpMLineIndex'] as int?;
    if (!link.seenCandidates.add((text, mid, index))) return;
    final ice = RTCIceCandidate(text, mid, index);
    final pc = link.connection;
    if (link.hasRemoteDescription && pc != null) {
      unawaited(_ignoreRtcError(() => pc.addCandidate(ice)));
    } else {
      link.pendingCandidates.add(ice);
    }
  }

  void _attachChannel(_PeerLink link, RTCDataChannel channel) {
    link.channel = channel;
    channel.onMessage = (message) {
      if (!message.isBinary && identical(link.channel, channel)) {
        _receiveGameMessage(link, message.text);
      }
    };
    channel.onDataChannelState = (state) {
      if (!identical(link.channel, channel)) return;
      if (state == RTCDataChannelState.RTCDataChannelOpen) {
        if (_isHost) {
          _peerIsReady(link);
          unawaited(_flushPendingOutgoing(link));
        } else {
          unawaited(_completeClientJoin(link));
          unawaited(_flushPendingOutgoing(link));
        }
      } else if (state == RTCDataChannelState.RTCDataChannelClosed) {
        _rtcFailed(link);
      }
    };
    final state = channel.state;
    if (state != null) channel.onDataChannelState?.call(state);
  }

  void _peerIsReady(_PeerLink link) {
    link.expiry?.cancel();
    link.expiry = null;
    if (link.joined) return;
    link.joined = true;
    _peerJoined.add(link.id);
  }

  Future<void> _completeClientJoin(_PeerLink link) async {
    if (_isConnected || !_isCurrent(link) || (_relayRequested && !link.relay)) {
      return;
    }
    _isConnected = true;

    if (!link.joined) {
      final message = _joinMessage!;
      final viaRelay = link.relay;
      try {
        await _sendGameMessage(link, message.toJson());
      } catch (_) {
        if (_isCurrent(link) && !link.relay) _rtcFailed(link);
        return;
      }
      if (!_isCurrent(link) || !_isConnected || link.relay != viaRelay) return;
      link.joined = true;
    }
    _stopJoinTimers();
    final joined = _joinCompleter;
    _joinCompleter = null;
    joined?.complete();
  }

  void _updateDisconnectGrace(_PeerLink link) {
    if (link.connectionDisconnected || link.iceDisconnected) {
      link.grace ??= Timer(disconnectGracePeriod, () => _rtcFailed(link));
    } else {
      link.grace?.cancel();
      link.grace = null;
    }
  }

  void _rtcFailed(_PeerLink link) {
    if (!_isCurrent(link) || link.rtcStopped) return;
    if (!_isHost) {
      _requestRelay(link);
      return;
    }

    unawaited(_closeRtc(link));
    if (enableRelayFallback && link.supportsRelay) {
      _sendRelay(link, 'fallback');
      link.expiry?.cancel();
      link.expiry = Timer(_relayTimeout, () => _removePeer(link));
    } else {
      _removePeer(link);
    }
  }

  void _requestRelay(_PeerLink link) {
    if (!_isCurrent(link) || link.relay || _relayRequested) return;
    if (!enableRelayFallback || !link.supportsRelay) {
      _failClient(TimeoutException('WebRTC 数据通道未能建立或已断开'));
      return;
    }
    _relayRequested = true;
    _isConnected = false;
    unawaited(_closeRtc(link));
    _joinDeadline?.cancel();
    _joinDeadline = Timer(_relayTimeout, () {
      _failClient(TimeoutException('房主未确认中继连接'));
    });
    _sendJoinOrRelayRequest();
    _startJoinRetry();
  }

  void _failClient(Object error) {
    _isConnected = false;
    _stopJoinTimers();
    final joined = _joinCompleter;
    _joinCompleter = null;
    if (joined != null) {
      joined.completeError(error);
    } else {
      final host = _hostLink;
      if (host != null) _peerLeft.add(host.id);
      unawaited(disconnect());
    }
  }

  void _sendRelay(_PeerLink link, String kind, [String? message]) {
    _signaling?.sendRelay(
      targetId: link.id,
      payloadJson: jsonEncode({
        'kind': kind,
        'attemptId': link.attemptId,
        'message': ?message,
      }),
    );
  }

  void _handleRelay(Map<String, dynamic> data) {
    final from = data['fromId'];
    final payload = data['payloadJson'];
    final signaling = _signaling;
    if (signaling == null ||
        data['targetId'] != signaling.selfId ||
        data['brokerUrl'] != signaling.brokerUrl ||
        payload is! String) {
      return;
    }
    final link = _isHost ? _peers[from] : _hostLink;
    if (link == null || from != link.id || !link.supportsRelay) return;

    final Map<String, dynamic> frame;
    try {
      frame = jsonDecode(payload) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    if (link.attemptId == null || frame['attemptId'] != link.attemptId) return;
    switch (frame['kind']) {
      case 'request' when _isHost:
        _activateRelay(link);
        _sendRelay(link, 'ack');
        _peerIsReady(link);
        break;
      case 'ack' when !_isHost && _relayRequested:
        _relayRequested = false;
        _activateRelay(link);
        unawaited(_completeClientJoin(link));
        break;
      case 'fallback' when !_isHost:
        _requestRelay(link);
        break;
      case 'message' when link.relay:
        final message = frame['message'];
        if (message is String) {
          link.lastRelayActivity = DateTime.now();
          _receiveGameMessage(link, message);
        }
        break;
      case 'heartbeat' when link.relay:
        link.lastRelayActivity = DateTime.now();
        break;
      case 'leave' when link.relay:
        if (_isHost) {
          _removePeer(link);
        } else {
          _failClient(StateError('房主已关闭中继连接'));
        }
        break;
    }
  }

  void _activateRelay(_PeerLink link) {
    link.lastRelayActivity = DateTime.now();
    if (link.relay) return;
    link.relay = true;
    unawaited(_closeRtc(link));
    _setTransportMode('relay');
    unawaited(_flushPendingOutgoing(link));
    _relayHeartbeat ??= Timer.periodic(_heartbeatInterval, (_) {
      final links = _isHost ? _peers.values.toList() : [_hostLink];
      for (final link in links) {
        if (link == null || !link.relay) continue;
        if (DateTime.now().difference(link.lastRelayActivity!) >
            _relayIdleTimeout) {
          if (_isHost) {
            _removePeer(link);
          } else {
            _failClient(TimeoutException('中继连接已断开'));
          }
        } else {
          _sendRelay(link, 'heartbeat');
        }
      }
    });
  }

  void _receiveGameMessage(_PeerLink link, String payload) {
    try {
      final message = GameMessage.fromJson(payload);
      if (_isHost) {
        final sender = switch (message.type) {
          GameMessageType.joinReq ||
          GameMessageType.leaveReq ||
          GameMessageType.blankGuess => message.payload['player_id'],
          GameMessageType.chat => message.payload['sender_id'],
          GameMessageType.vote => message.payload['voter_id'],
          GameMessageType.night => message.payload['actor_id'],
          _ => null,
        };
        if (sender != link.id) return;
        if (message.type == GameMessageType.joinReq) {
          if (link.joinMessageReceived) return;
          link.joinMessageReceived = true;
        }
      }
      _messages.add(message);
    } catch (_) {}
  }

  void _setTransportMode(String mode) {
    if (_transportLinkMode == mode) return;
    _transportLinkMode = mode;
    _modeChanges.add(mode);
  }

  void _refreshHostMode() {
    _setTransportMode(
      _peers.values.any((link) => link.relay) ? 'relay' : 'p2p',
    );
  }

  void _removePeer(_PeerLink link) {
    if (!_isCurrent(link)) return;
    _peers.remove(link.id);
    link.expiry?.cancel();
    unawaited(_closeRtc(link));
    _refreshHostMode();
    if (link.joined) _peerLeft.add(link.id);
  }

  Future<void> _flushPendingOutgoing(_PeerLink link) async {
    if (link.pendingOutgoing.isEmpty || !_isCurrent(link)) return;
    final queued = link.pendingOutgoing.toList();
    link.pendingOutgoing.clear();
    for (final payload in queued) {
      await _sendGameMessage(link, payload);
    }
  }

  Future<void> _sendGameMessage(_PeerLink link, String payload) async {
    if (link.relay) {
      _sendRelay(link, 'message', payload);
    } else {
      final channel = link.channel;
      if (channel?.state == RTCDataChannelState.RTCDataChannelOpen) {
        await channel!.send(RTCDataChannelMessage(payload));
      } else if (link.pendingOutgoing.length < 32) {
        link.pendingOutgoing.add(payload);
      }
    }
  }

  @override
  Future<void> sendToHost(GameMessage message) async {
    final host = _hostLink;
    if (host != null && _isConnected) {
      await _sendGameMessage(host, message.toJson());
    }
  }

  @override
  Future<void> sendToPeer(String peerId, GameMessage message) async {
    final link = _peers[peerId];
    if (link != null) await _sendGameMessage(link, message.toJson());
  }

  @override
  Future<void> broadcast(GameMessage message) async {
    final payload = message.toJson();
    await Future.wait(
      _peers.values.map((link) => _sendGameMessage(link, payload)),
    );
  }

  @override
  Future<void> disconnect() async {
    _isConnected = false;
    _roomId = null;
    _stopJoinTimers();
    _relayHeartbeat?.cancel();
    _relayHeartbeat = null;
    _relayRequested = false;
    final joined = _joinCompleter;
    _joinCompleter = null;
    joined?.completeError(StateError('加入房间已取消'));
    _joinMessage = null;
    _joinAttemptId = null;

    final links = [
      ..._peers.values,
      if (_hostLink case final _PeerLink host) host,
    ];
    _peers.clear();
    _hostLink = null;
    for (final link in links) {
      link.expiry?.cancel();
      if (link.relay) _sendRelay(link, 'leave');
    }
    _signaling?.disconnect();
    _signaling = null;
    _setTransportMode('p2p');
    await Future.wait(links.map(_closeRtc));
  }

  Future<void> _closeRtc(_PeerLink link) async {
    link.rtcStopped = true;
    link.grace?.cancel();
    link.grace = null;
    final channel = link.channel;
    final pc = link.connection;
    link.channel = null;
    link.connection = null;
    link.pendingCandidates.clear();
    link.localCandidates.clear();
    link.seenCandidates.clear();
    if (channel != null) await _ignoreRtcError(channel.close);
    if (pc != null) await _disposeConnection(pc);
  }

  static Future<void> _disposeConnection(RTCPeerConnection pc) async {
    await _ignoreRtcError(pc.close);
    await _ignoreRtcError(pc.dispose);
  }

  static Future<void> _ignoreRtcError(Future<void> Function() operation) async {
    try {
      await operation();
    } catch (_) {}
  }
}

class _PeerLink {
  _PeerLink(this.id, this.attemptId, {required this.supportsRelay});

  final String id;
  final String? attemptId;
  bool supportsRelay;
  final pendingOutgoing = <String>[];
  RTCPeerConnection? connection;
  RTCDataChannel? channel;
  RTCSessionDescription? localDescription;
  final localCandidates = <RTCIceCandidate>[];
  final pendingCandidates = <RTCIceCandidate>[];
  final seenCandidates = <(String, String?, int?)>{};
  bool negotiationStarted = false;
  bool settingRemoteDescription = false;
  bool hasRemoteDescription = false;
  bool rtcStopped = false;
  bool joined = false;
  bool joinMessageReceived = false;
  bool relay = false;
  bool connectionDisconnected = false;
  bool iceDisconnected = false;
  Timer? grace;
  Timer? expiry;
  DateTime? lastRelayActivity;
}
