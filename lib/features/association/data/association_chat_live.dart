import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

class AssociationChatLive {
  AssociationChatLive(this._request, this._current) {
    _events = StreamController<void>.broadcast(
      onListen: _connect,
      onCancel: _stop,
    );
  }

  final Future<Map<String, dynamic>> Function(String, Map<String, dynamic>?)
  _request;
  final bool Function() _current;
  late final StreamController<void> _events;
  WebSocketChannel? _socket;
  Timer? _retry;
  int _generation = 0;
  bool _subscribed = false;

  Stream<void> get changes => _events.stream;

  void _stop() {
    ++_generation;
    _retry?.cancel();
    _resetSocket();
  }

  void _resetSocket() {
    _subscribed = false;
    final socket = _socket;
    _socket = null;
    if (socket != null)
      unawaited(socket.sink.close().then<void>((_) {}, onError: (_) {}));
  }

  bool _valid(int generation) =>
      generation == _generation && _events.hasListener && _current();

  void _retryConnection(int generation) {
    if (!_valid(generation)) return;
    _stop();
    _retry = Timer(const Duration(seconds: 10), _connect);
  }

  Future<void> _connect() async {
    final generation = ++_generation;
    if (!_valid(generation)) return;
    try {
      final config = await _request('GET', null);
      if (!_valid(generation) || config['enabled'] != true) return;

      final cluster = config['cluster'] as String;
      final key = config['key'] as String;
      final channel = config['channel'] as String;
      if (!RegExp(r'^[a-z0-9]+$').hasMatch(cluster)) return;
      final socket = WebSocketChannel.connect(
        Uri(
          scheme: 'wss',
          host: 'ws-$cluster.pusher.com',
          pathSegments: ['app', key],
          queryParameters: {
            'protocol': '7',
            'client': 'haq-flutter',
            'version': '1.0',
          },
        ),
      );
      _socket = socket;
      _retry = Timer(
        const Duration(seconds: 12),
        () => _retryConnection(generation),
      );
      await socket.ready.timeout(const Duration(seconds: 8));
      if (!_valid(generation)) return;
      socket.stream.listen(
        (event) async {
          if (!_valid(generation)) {
            if (identical(_socket, socket)) _stop();
            return;
          }
          try {
            final frame = jsonDecode(event as String) as Map;
            switch (frame['event']) {
              case 'pusher:connection_established':
                final details = jsonDecode(frame['data'] as String) as Map;
                final auth = await _request('POST', {
                  'socket_id': details['socket_id'],
                  'channel_name': channel,
                });
                if (!_valid(generation)) return;
                socket.sink.add(
                  jsonEncode({
                    'event': 'pusher:subscribe',
                    'data': {'channel': channel, 'auth': auth['auth']},
                  }),
                );
              case 'pusher:ping':
                socket.sink.add(
                  jsonEncode({'event': 'pusher:pong', 'data': {}}),
                );
              case 'pusher_internal:subscription_succeeded':
                if (frame['channel'] == channel) {
                  _retry?.cancel();
                  _subscribed = true;
                  _events.add(null);
                }
              case 'chat.changed':
                if (_subscribed && frame['channel'] == channel) {
                  _events.add(null);
                }
              case 'pusher:error':
                _retryConnection(generation);
            }
          } catch (_) {
            _retryConnection(generation);
          }
        },
        onError: (_) => _retryConnection(generation),
        onDone: () => _retryConnection(generation),
        cancelOnError: true,
      );
    } catch (_) {
      _retryConnection(generation);
    }
  }
}
