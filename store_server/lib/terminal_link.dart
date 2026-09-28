import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// The adapter — the only code in this sample that talks to the card terminal.
///
/// This is the "middle stage" the article is about. It is deliberately thin,
/// and the thinness is the argument: everything a store app wants from a
/// payment terminal is *ask for an authorization and hear the verdict*. Card
/// data, the approval algorithm and the acquirer link stay inside the terminal's
/// certified enclave and are never reimplemented here.
///
/// On a bench the far end is [terminal_sim] speaking line-JSON over a pipe. On
/// a real counter you replace the two lines that open the channel with a serial
/// or USB port; nothing else in this file changes, because the message shape is
/// the terminal's, not ours.
class TerminalLink {
  TerminalLink({this.requestTimeout = const Duration(seconds: 3)});

  /// How long we wait for the enclave before we give up on a request.
  ///
  /// The simulator answers in ~70-160 ms, matching the acquirer round trip that
  /// dominates a real approval. Three seconds is far above that spread on
  /// purpose: a timeout here must mean "the terminal is gone", not "the
  /// terminal was slower than usual". Tightening it to a few hundred
  /// milliseconds turns ordinary approvals into failures — and a payment you
  /// reported as failed but that actually went through is the worst outcome
  /// this adapter can produce.
  final Duration requestTimeout;

  late final Process _proc;
  final _pending = <int, Completer<Map<String, dynamic>>>{};
  int _nextId = 1;

  /// Everything that crossed the link, oldest first, as the wire saw it.
  /// The article prints this verbatim; it is the evidence that the exchange
  /// really happened rather than being described.
  final List<String> transcript = <String>[];

  Future<void> start(String executable) async {
    _proc = await Process.start(executable, const []);
    _proc.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_onLine);
    _proc.stderr.drain<void>();
  }

  void _onLine(String line) {
    if (line.trim().isEmpty) return;
    transcript.add('<= $line');
    final reply = jsonDecode(line) as Map<String, dynamic>;
    final completer = _pending.remove(reply['id'] as int);
    completer?.complete(reply);
  }

  /// Send one request and wait for the reply that carries the same id.
  ///
  /// Requests are correlated by id rather than by arrival order because the
  /// link is a stream, not a call stack: a status poll issued while an
  /// authorization is still in flight must not steal the authorization's reply.
  Future<Map<String, dynamic>> call(
    String tool, [
    Map<String, dynamic> args = const {},
  ]) async {
    final id = _nextId++;
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;

    final request = jsonEncode({'id': id, 'tool': tool, 'args': args});
    transcript.add('=> $request');
    _proc.stdin.writeln(request);

    final reply = await completer.future.timeout(
      requestTimeout,
      onTimeout: () {
        _pending.remove(id);
        throw TimeoutException('terminal did not answer $tool', requestTimeout);
      },
    );
    if (reply['ok'] != true) {
      throw StateError('terminal refused $tool: ${reply['error']}');
    }
    return (reply['result'] as Map).cast<String, dynamic>();
  }

  void dispose() => _proc.kill();
}
