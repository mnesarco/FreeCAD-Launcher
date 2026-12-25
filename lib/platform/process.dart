// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:convert';
import 'dart:io';

class ProcessSpec {
  const ProcessSpec({
    required this.executable,
    this.arguments = const [],
    this.environment = const {},
    this.workingDirectory,
    this.includeParentEnvironment = false,
  });

  final String executable;
  final List<String> arguments;
  final Map<String, String> environment;
  final String? workingDirectory;
  final bool includeParentEnvironment;
}

class ProcessResult {
  const ProcessResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
  });

  final int exitCode;
  final String stdout;
  final String stderr;

  bool get isSuccess => exitCode == 0;
}

class ProcessTimeoutException implements Exception {
  const ProcessTimeoutException(this.executable, this.timeout);

  final String executable;
  final Duration timeout;

  @override
  String toString() => 'Process "$executable" timed out after $timeout';
}

abstract interface class ProcessHandle {
  Stream<List<int>> get stdout;

  Stream<List<int>> get stderr;

  Future<int> get exitCode;

  Future<void> closeStdin();

  bool kill([ProcessSignal signal = ProcessSignal.sigterm]);
}

abstract interface class ProcessLauncher {
  Future<ProcessHandle> start(ProcessSpec spec);
}

class IoProcessLauncher implements ProcessLauncher {
  const IoProcessLauncher();

  @override
  Future<ProcessHandle> start(ProcessSpec spec) async {
    // An empty environment with `includeParentEnvironment: false` makes
    // Dart build a one-wchar environment block on Windows, which
    // CreateProcessW rejects with ERROR_INVALID_PARAMETER (7zr extraction).
    final emptyEnvironment = spec.environment.isEmpty;
    final process = await Process.start(
      spec.executable,
      spec.arguments,
      environment: emptyEnvironment ? null : spec.environment,
      workingDirectory: spec.workingDirectory,
      includeParentEnvironment: emptyEnvironment && Platform.isWindows
          ? true
          : spec.includeParentEnvironment,
      runInShell: false,
    );
    return IoProcessHandle(process);
  }
}

class IoProcessHandle implements ProcessHandle {
  IoProcessHandle(this._process);

  final Process _process;

  @override
  Stream<List<int>> get stdout => _process.stdout;

  @override
  Stream<List<int>> get stderr => _process.stderr;

  @override
  Future<int> get exitCode => _process.exitCode;

  @override
  Future<void> closeStdin() async {
    try {
      await _process.stdin.close();
    } on Object {
      // The process may have exited already; EOF is best-effort.
    }
  }

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    if (Platform.isWindows) {
      unawaited(_killTreeWindows());
      return true;
    }
    return _process.kill(signal);
  }

  Future<void> _killTreeWindows() async {
    try {
      final killer = await Process.start(
        'taskkill',
        ['/pid', '${_process.pid}', '/T', '/F'],
        runInShell: false,
      );
      await killer.exitCode;
    } catch (_) {
      _process.kill();
    }
  }
}

class ProcessRunner {
  ProcessRunner({ProcessLauncher launcher = const IoProcessLauncher()})
    : _launcher = launcher;

  final ProcessLauncher _launcher;

  static const Duration _killGrace = Duration(seconds: 2);

  Future<ProcessHandle> start(ProcessSpec spec) => _launcher.start(spec);

  Future<ProcessResult> run(
    ProcessSpec spec, {
    Duration? timeout,
    void Function(String line)? onStdout,
    void Function(String line)? onStderr,
  }) async {
    final handle = await _launcher.start(spec);
    // Some tools (e.g. FreeCAD) fall back to an interactive prompt when stdin
    // stays open; `run` is non-interactive, so give the child EOF.
    await handle.closeStdin();
    final stdoutBuffer = StringBuffer();
    final stderrBuffer = StringBuffer();

    final subscriptions = [
      _consume(handle.stdout, stdoutBuffer, onStdout),
      _consume(handle.stderr, stderrBuffer, onStderr),
    ];
    final drained = Future.wait([
      for (final subscription in subscriptions) subscription.asFuture<void>(),
    ])..ignore();

    var timedOut = false;
    Future<int> exitFuture = handle.exitCode;
    if (timeout != null) {
      exitFuture = exitFuture.timeout(
        timeout,
        onTimeout: () {
          timedOut = true;
          handle.kill();
          return -1;
        },
      );
    }

    final exitCode = await exitFuture;

    if (timedOut) {
      final exited = await handle.exitCode
          .then((_) => true)
          .timeout(_killGrace, onTimeout: () => false);
      if (!exited) {
        handle.kill(ProcessSignal.sigkill);
      }
      // A surviving grandchild can keep the pipes open forever; stop reading them.
      await drained.timeout(_killGrace, onTimeout: () => const []);
      for (final subscription in subscriptions) {
        unawaited(subscription.cancel());
      }
      throw ProcessTimeoutException(spec.executable, timeout!);
    }
    await drained;

    return ProcessResult(
      exitCode: exitCode,
      stdout: stdoutBuffer.toString(),
      stderr: stderrBuffer.toString(),
    );
  }

  StreamSubscription<String> _consume(
    Stream<List<int>> stream,
    StringBuffer buffer,
    void Function(String line)? onLine,
  ) {
    return stream
        // Windows tools write the ANSI code page when piped, so bytes may not be UTF-8.
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(
          (line) {
            buffer.writeln(line);
            onLine?.call(line);
          },
          cancelOnError: true,
        );
  }
}
