import 'dart:async';

abstract class BrowserWsClient {
  Stream<String> get messages;
  Stream<void> get onDone;
  void send(String text);
  Future<void> close();
}
