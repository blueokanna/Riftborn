import 'dart:convert';
import 'dart:io';

void main() {
  final sdk = Directory(Platform.resolvedExecutable)
      .parent
      .parent
      .parent
      .parent
      .parent;
  final host = Platform.isWindows
      ? 'windows-x64'
      : Platform.isMacOS
      ? 'darwin-x64'
      : 'linux-x64';
  final compiler =
      '${sdk.path}/bin/cache/artifacts/engine/$host/impellerc${Platform.isWindows ? '.exe' : ''}';
  Directory('assets').createSync();
  final spec = jsonEncode({
    'FoldVertex': {'file': 'shaders/fold.vert', 'type': 'vertex'},
    'FoldFragment': {'file': 'shaders/fold.frag', 'type': 'fragment'},
  });
  final result = Process.runSync(compiler, [
    '--shader-bundle=$spec',
    '--sl=assets/fold.shaderbundle',
  ]);
  stdout.write(result.stdout);
  stderr.write(result.stderr);
  exitCode = result.exitCode;
}
