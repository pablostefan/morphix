import 'dart:io';

import 'package:path/path.dart' as p;

import 'project.dart';
import 'yaml_subset.dart';

/// Startup selection, never controlled by MCP tool arguments.
class WorkspaceSelection {
  const WorkspaceSelection(this.root, this.scope, this.studioUrl);
  final String root;
  final String? scope;
  final String? studioUrl;

  static WorkspaceSelection resolve(String root, String? scope) {
    if (scope == null) return WorkspaceSelection(root, null, null);
    if (!RegExp(r'^[a-z0-9][a-z0-9_-]*$').hasMatch(scope)) {
      throw MorphixMcpException('Escopo inválido: $scope');
    }
    try {
      final base = Directory(root).resolveSymbolicLinksSync();
      final workspace = _safeFile(base, 'morphix.workspace.yaml');
      final yaml = parseYamlSubset(
        workspace.readAsStringSync(),
        rejectDuplicateKeys: true,
      );
      final scopes = yaml['scopes'];
      final entry = scopes is Map ? scopes[scope] : null;
      if (entry is! Map) {
        throw MorphixMcpException('Escopo desconhecido: $scope');
      }
      final config = entry['config'];
      if (config is! String || p.posix.basename(config) != 'morphix.yaml') {
        throw MorphixMcpException(
          'Configuração inválida para o escopo $scope.',
        );
      }
      final file = _safeFile(base, config);
      final studio = entry['studio_url'];
      if (studio != null) {
        final uri = studio is String ? Uri.tryParse(studio) : null;
        if (uri == null ||
            studio is! String ||
            !studio.toLowerCase().startsWith('https://') ||
            RegExp(r'[\s\\\x00-\x1f\x7f]').hasMatch(studio) ||
            studio
                .substring('https://'.length)
                .split('/')
                .first
                .contains('@') ||
            uri.port > 65535 ||
            uri.scheme != 'https' ||
            uri.host.isEmpty ||
            uri.userInfo.isNotEmpty ||
            uri.hasQuery ||
            uri.hasFragment) {
          throw MorphixMcpException(
            'studio_url deve ser uma URL HTTPS pública sem credenciais, query ou fragmento.',
          );
        }
      }
      return WorkspaceSelection(p.dirname(file.path), scope, studio as String?);
    } on FileSystemException {
      throw MorphixMcpException(
        'Workspace ou configuração do escopo indisponível ou com caminho inseguro.',
      );
    } on FormatException {
      throw MorphixMcpException('morphix.workspace.yaml inválido.');
    }
  }

  static File _safeFile(String base, String relative) {
    if (p.isAbsolute(relative) ||
        relative.contains('\\') ||
        relative
            .split('/')
            .any((part) => part.isEmpty || part == '..' || part == '.')) {
      throw MorphixMcpException('Caminho de workspace inválido.');
    }
    var current = base;
    for (final part in relative.split('/')) {
      current = p.join(current, part);
      if (FileSystemEntity.typeSync(current, followLinks: false) ==
          FileSystemEntityType.link) {
        throw MorphixMcpException(
          'Caminho de workspace não pode usar symlinks.',
        );
      }
    }
    final file = File(current);
    if (!file.existsSync()) {
      throw MorphixMcpException(
        'Arquivo de workspace ou configuração não encontrado.',
      );
    }
    return file;
  }
}
