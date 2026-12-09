/// Structural impact graph of a Flutter design system for Morphix.
///
/// See `docs/plans/impact-graph.md`. This package is never a dependency of
/// `morphix` or of the team's app: the CLI runs it from an isolated
/// `.dart_tool/morphix/graph/` package.
library;

export 'src/cli.dart'
    show exitFailure, exitInput, exitOk, exitUsage, readGraph, runCli;
export 'src/extract.dart'
    show
        GraphInputException,
        analyzerVersion,
        buildGraph,
        componentIdFromClassName,
        slugifyIdentifier;
export 'src/impact.dart';
export 'src/model.dart';
export 'src/mocks.dart' show MocksResult, generateMocks, renderMocks;
