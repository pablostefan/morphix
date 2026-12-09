import 'dart:io';

import 'package:morphix_mcp/src/cli.dart';

Future<void> main(List<String> args) async {
  exitCode = await runCli(args);
}
