/// Read-only, pure Dart access to Morphix agent catalog snapshots.
library;

export 'catalog_support.dart'
    show
        AgentCatalogException,
        AgentJson,
        agentCatalogRelativePath,
        agentCatalogSchemaVersion,
        maxCatalogSearchLimit;
export 'src/agent_catalog.dart' show AgentCatalog;
