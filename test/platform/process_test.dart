// SPDX-FileCopyrightText: 2026 Frank Martínez <mnesarco at gmail>
// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:freecad_launcher/platform/process.dart';

import '../helpers/fake_process.dart';

void main() {
  late FakeProcessLauncher fake;
  late ProcessRunner runner;

  setUp(() {
    fake = FakeProcessLauncher();
    runner = ProcessRunner(launcher: fake);
  });

  test('collects stdout, stderr and the exit code', () async {
    final future = runner.run(
      const ProcessSpec(executable: 'python', arguments: ['-c', 'print(1)']),
    );
    await pumpEventQueue();

    final handle = fake.handles.single;
    handle.emitStdout('hello\nworld\n');
    handle.emitStderr('warning\n');
    handle.exit(0);

    final result = await future;

    expect(result.exitCode, 0);
    expect(result.isSuccess, isTrue);
    expect(result.stdout, 'hello\nworld\n');
    expect(result.stderr, 'warning\n');
  });

  test('streams decoded lines to callbacks', () async {
    final stdoutLines = <String>[];
    final stderrLines = <String>[];

    final future = runner.run(
      const ProcessSpec(executable: 'pip', arguments: ['install', 'numpy']),
      onStdout: stdoutLines.add,
      onStderr: stderrLines.add,
    );
    await pumpEventQueue();

    final handle = fake.handles.single;
    handle.emitStdout('a\nb\n');
    handle.emitStderr('e\n');
    handle.exit(0);
    await future;

    expect(stdoutLines, ['a', 'b']);
    expect(stderrLines, ['e']);
  });

  test('returns non-zero exit codes without throwing', () async {
    final future = runner.run(const ProcessSpec(executable: 'python'));
    await pumpEventQueue();

    fake.handles.single.exit(2);

    final result = await future;
    expect(result.exitCode, 2);
    expect(result.isSuccess, isFalse);
  });

  test('closes stdin so child tools do not wait for input', () async {
    final future = runner.run(
      const ProcessSpec(executable: 'freecad', arguments: ['--console']),
    );
    await pumpEventQueue();

    final handle = fake.handles.single;
    expect(handle.stdinClosed, isTrue);
    handle.exit(0);
    await future;
  });

  test('kills the process and throws on timeout', () async {
    final future = runner.run(
      const ProcessSpec(executable: 'pip'),
      timeout: const Duration(milliseconds: 20),
    );
    await pumpEventQueue();

    await expectLater(future, throwsA(isA<ProcessTimeoutException>()));
    expect(fake.handles.single.killed, isTrue);
  });

  test('a timeout does not wait for a child that keeps the pipes open', () async {
    final handle = _StuckHandle();
    final stopwatch = Stopwatch()..start();

    await expectLater(
      ProcessRunner(launcher: _StuckLauncher(handle)).run(
        const ProcessSpec(executable: 'stuck'),
        timeout: const Duration(milliseconds: 20),
      ),
      throwsA(isA<ProcessTimeoutException>()),
    );

    expect(handle.signals, [ProcessSignal.sigterm, ProcessSignal.sigkill]);
    expect(stopwatch.elapsed, lessThan(const Duration(seconds: 8)));
  });

  test('replaces bytes that are not UTF-8 instead of failing', () async {
    final future = runner.run(const ProcessSpec(executable: 'explorer.exe'));
    await pumpEventQueue();

    fake.handles.single
      ..emitStdoutBytes([0x63, 0x61, 0x66, 0xE9, 0x0A])
      ..exit(0);

    expect((await future).stdout, 'caf\u{FFFD}\n');
  });

  test('propagates launcher failures', () async {
    fake.error = const ProcessException('missing', []);

    await expectLater(
      runner.run(const ProcessSpec(executable: 'nope')),
      throwsA(isA<ProcessException>()),
    );
  });

  test('passes arguments verbatim without a shell', () async {
    const tricky = r'$(whoami); echo "pwned" && rm -rf /';
    final future = runner.run(const ProcessSpec(executable: 'echo', arguments: [tricky]));
    await pumpEventQueue();

    fake.handles.single.exit(0);
    await future;

    expect(fake.specs.single.executable, 'echo');
    expect(fake.specs.single.arguments, [tricky]);
    expect(fake.specs.single.includeParentEnvironment, isFalse);
  });

  test('passes the environment map through to the launcher', () async {
    const spec = ProcessSpec(
      executable: 'python',
      environment: {'FREECAD_USER_HOME': '/data/profiles/p1'},
    );
    final future = runner.run(spec);
    await pumpEventQueue();

    fake.handles.single.exit(0);
    await future;

    expect(fake.specs.single.environment, {'FREECAD_USER_HOME': '/data/profiles/p1'});
  });

  test('executes a real process with special characters intact', () async {
    if (Platform.isWindows) {
      return;
    }
    const tricky = r'$(whoami); echo "pwned"';
    final result = await ProcessRunner().run(
      const ProcessSpec(executable: '/bin/echo', arguments: [tricky]),
    );

    expect(result.exitCode, 0);
    expect(result.stdout.trim(), tricky);
  });

  test('executes a real process with an empty environment on Windows', () async {
    if (!Platform.isWindows) {
      return;
    }
    final result = await ProcessRunner().run(
      const ProcessSpec(executable: 'cmd.exe', arguments: ['/c', 'exit', '0']),
    );

    expect(result.exitCode, 0);
  });
}

/// Ignores every signal and never closes its pipes.
class _StuckHandle implements ProcessHandle {
  final List<ProcessSignal> signals = [];

  @override
  final Stream<List<int>> stdout = StreamController<List<int>>().stream;

  @override
  final Stream<List<int>> stderr = StreamController<List<int>>().stream;

  @override
  final Future<int> exitCode = Completer<int>().future;

  @override
  Future<void> closeStdin() async {}

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    signals.add(signal);
    return true;
  }
}

class _StuckLauncher implements ProcessLauncher {
  const _StuckLauncher(this.handle);

  final ProcessHandle handle;

  @override
  Future<ProcessHandle> start(ProcessSpec spec) async => handle;
}
