import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// The socket, abstracted just far enough that a test can stand in for
/// Home Assistant. The connection logic never touches dart:io directly.
abstract class HaTransport {
  Stream<String> get messages;
  void send(String data);

  /// A binary frame: Home Assistant's binary handlers, the voice pipeline's
  /// audio.
  void sendBytes(List<int> data);
  Future<void> close();
}

class WebSocketTransport implements HaTransport {
  WebSocketTransport._(this._ws);

  final WebSocket _ws;

  /// A socket that dies without a goodbye - Wi-Fi roaming, an AP restart -
  /// looks exactly like a quiet one, and a panel would show old states until
  /// TCP gave up, which can take many minutes. dart:io closes the socket when
  /// a ping goes unanswered, and the close is what starts the reconnect.
  ///
  /// [timeout] is for the whole handshake. HttpClient's own covers no more
  /// than the TCP connection: a Home Assistant that takes the connection and
  /// then says nothing, as one stuck while starting does, held the panel for
  /// good, with nothing left to try again.
  static Future<WebSocketTransport> connect(
    Uri uri, {
    Duration ping = const Duration(seconds: 20),
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    final opening = WebSocket.connect(uri.toString(), customClient: client);
    final WebSocket ws;
    try {
      ws = await opening.timeout(timeout);
    } on TimeoutException {
      // one that opens after all has nobody to use it
      unawaited(opening.then<void>((late) => late.close(), onError: (_) {}));
      client.close(force: true);
      rethrow;
    }
    ws.pingInterval = ping;
    return WebSocketTransport._(ws);
  }

  @override
  Stream<String> get messages => _ws.map((d) => d.toString());

  @override
  void send(String data) => _ws.add(data);

  @override
  void sendBytes(List<int> data) =>
      _ws.add(data is Uint8List ? data : Uint8List.fromList(data));

  @override
  Future<void> close() => _ws.close();
}
