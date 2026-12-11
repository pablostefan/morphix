import 'dart:io';

import 'package:morphix_catalog/morphix_catalog.dart';
import 'package:path/path.dart' as p;

import 'project.dart';

const catalogToolNames = ['morphix_catalog_search', 'morphix_catalog_get'];

/// The only source this service can read is a snapshot in the workspace trusted
/// at process startup. Tool arguments never select a path, command or root.
class CatalogService {
  CatalogService(String workspace) : workspace = _trustedRoot(workspace);

  final String workspace;

  static String _trustedRoot(String path) {
    try {
      final directory = Directory(path);
      if (!directory.existsSync()) {
        throw MorphixMcpException('Repository directory unavailable.');
      }
      return directory.resolveSymbolicLinksSync();
    } on FileSystemException {
      throw MorphixMcpException('Repository directory unavailable.');
    }
  }

  AgentJson call(String name, AgentJson args) {
    try {
      final search = name == catalogToolNames[0];
      if (!search && name != catalogToolNames[1]) {
        throw const AgentCatalogException('Unknown catalog operation.');
      }
      final allowed = search
          ? const {'query', 'kind', 'limit', 'cursor'}
          : const {'id'};
      if (args.keys.any((key) => !allowed.contains(key))) {
        throw const AgentCatalogException('Unexpected tool argument.');
      }

      final query = args['query'];
      final id = args['id'];
      final kind = args['kind'];
      final cursor = args.containsKey('cursor') ? args['cursor'] : 0;
      final limit = args.containsKey('limit') ? args['limit'] : 10;
      if (search) {
        if (query is! String) {
          throw const AgentCatalogException(
            'Expected one query or entry id for search/show.',
          );
        }
        if (limit is! int ||
            limit < 1 ||
            limit > maxCatalogSearchLimit ||
            cursor is! int ||
            cursor < 0 ||
            (args.containsKey('kind') &&
                !const {'component', 'preview'}.contains(kind))) {
          throw const AgentCatalogException(
            'Invalid --kind, --limit or --cursor.',
          );
        }
      } else if (id is! String) {
        throw const AgentCatalogException(
          'Expected one query or entry id for search/show.',
        );
      }

      // The initial workspace can itself be reached through a symlink, but
      // once resolved, that pinned root must not be redirected between calls.
      try {
        if (_trustedRoot(workspace) != workspace) {
          throw MorphixMcpException('Workspace changed.');
        }
      } on MorphixMcpException {
        throw const AgentCatalogException(
          'Trusted workspace unavailable or changed.',
          status: 'unavailable',
        );
      }

      final catalog = AgentCatalog.open(
        p.join(workspace, agentCatalogRelativePath),
        localRoot: workspace,
      );
      return search
          ? catalog.search(
              query as String,
              kind: kind as String?,
              limit: limit as int,
              cursor: cursor as int,
            )
          : catalog.show(id as String);
    } on AgentCatalogException catch (error) {
      return _failure(error.status, error.message);
    } on FormatException {
      return _failure('error', 'Malformed catalog JSON or source text.');
    } on FileSystemException {
      return _failure('error', 'Could not read or write catalog artifacts.');
    } catch (_) {
      return _failure('error', 'Could not process catalog data.');
    }
  }

  AgentJson _failure(String status, String message) => {
    'schemaVersion': agentCatalogSchemaVersion,
    'status': status,
    'diagnostics': [message],
  };
}
