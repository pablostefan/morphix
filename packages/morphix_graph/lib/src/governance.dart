/// Syntactic governance checks for consumer Dart files.
library;

import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:path/path.dart' as p;

/// Scans each configured path as a separate module. Results contain names,
/// never source snippets or argument values.
Map<String, dynamic> scanGovernance({
  required Directory root,
  required List<String> paths,
  required List<String> components,
  required Map<String, String> equivalents,
  required List<String> exclude,
  Set<String>? resolvedFiles,
  List<Map<String, Object?>> deprecatedUsages = const [],
}) {
  final base = p.normalize(p.absolute(root.path));
  final physicalRoot = root.resolveSymbolicLinksSync();
  String resolve(String relative) {
    final absolute = p.normalize(p.join(base, relative));
    if (p.isAbsolute(relative) ||
        (absolute != base && !p.isWithin(base, absolute))) {
      throw FormatException('Path must be relative to root: $relative');
    }
    return absolute;
  }

  if (paths.isEmpty || paths.any((path) => path.trim().isEmpty)) {
    throw const FormatException('Modules must not be empty');
  }
  final modulePaths = paths.map(resolve).toList();
  for (var i = 0; i < modulePaths.length; i++) {
    for (var j = 0; j < i; j++) {
      if (modulePaths[i] == modulePaths[j] ||
          p.isWithin(modulePaths[i], modulePaths[j]) ||
          p.isWithin(modulePaths[j], modulePaths[i])) {
        throw const FormatException('Modules must not overlap');
      }
    }
    final type = FileSystemEntity.typeSync(modulePaths[i]);
    if (type != FileSystemEntityType.file &&
        type != FileSystemEntityType.directory) {
      throw FormatException('Module does not exist: ${paths[i]}');
    }
    final physical = type == FileSystemEntityType.file
        ? File(modulePaths[i]).resolveSymbolicLinksSync()
        : Directory(modulePaths[i]).resolveSymbolicLinksSync();
    if (physical != physicalRoot && !p.isWithin(physicalRoot, physical)) {
      throw FormatException('Module escapes root: ${paths[i]}');
    }
  }
  final excluded = exclude.map(resolve).toList();
  bool isExcluded(String file) =>
      excluded.any((entry) => file == entry || p.isWithin(entry, file));

  final byFile = <String, List<Map<String, Object?>>>{};
  for (final usage in deprecatedUsages) {
    (byFile[usage['file'] as String] ??= []).add(usage);
  }
  final modules = <Map<String, dynamic>>[];
  final findings = <Map<String, dynamic>>[];
  for (final module in paths) {
    final path = resolve(module);
    final files = <String>[];
    if (!isExcluded(path)) {
      if (FileSystemEntity.typeSync(path, followLinks: false) ==
          FileSystemEntityType.file) {
        if (p.extension(path) == '.dart') files.add(path);
      } else if (FileSystemEntity.typeSync(path, followLinks: false) ==
          FileSystemEntityType.directory) {
        files.addAll(
          Directory(path)
              .listSync(recursive: true, followLinks: false)
              .whereType<File>()
              .map((file) => file.path)
              .where(
                (file) => p.extension(file) == '.dart' && !isExcluded(file),
              ),
        );
      }
    }
    files.sort();
    if (files.isEmpty) {
      throw FormatException('Module has no Dart files: $module');
    }
    var deprecated = 0;
    var usages = 0;
    var candidates = 0;
    for (final file in files) {
      final source = File(file).readAsStringSync();
      final result = parseString(
        content: source,
        path: file,
        throwIfDiagnostics: false,
      );
      if (result.errors.isNotEmpty) {
        throw FormatException(
          'Invalid Dart file: ${p.relative(file, from: base)}',
        );
      }
      final visitor = _GovernanceVisitor(
        module: module,
        file: p.relative(file, from: base).replaceAll('\\', '/'),
        lineInfo: result.lineInfo,
        components: components.toSet(),
        equivalents: equivalents,
        findings: findings,
      );
      if (resolvedFiles != null) {
        if (!resolvedFiles.contains(visitor.file)) {
          throw FormatException(
            'File outside graph coverage: ${visitor.file}. Check graph.consumers and analysis exclusions.',
          );
        }
        for (final usage in byFile[visitor.file] ?? const []) {
          findings.add({
            'module': module,
            'file': visitor.file,
            'line': usage['line'],
            'column': usage['column'],
            'rule': 'deprecated',
            'value': usage['symbol'],
          });
          deprecated++;
        }
      }
      result.unit.accept(visitor);
      usages += visitor.usages;
      candidates += visitor.candidates;
    }
    modules.add({
      'path': module,
      'files': files.length,
      if (resolvedFiles != null) 'deprecated': deprecated,
      'usages': usages,
      'candidates': candidates,
    });
  }
  return {'schemaVersion': 1, 'modules': modules, 'findings': findings};
}

class _GovernanceVisitor extends RecursiveAstVisitor<void> {
  _GovernanceVisitor({
    required this.module,
    required this.file,
    required this.lineInfo,
    required this.components,
    required this.equivalents,
    required this.findings,
  });

  final String module;
  final String file;
  final LineInfo lineInfo;
  final Set<String> components;
  final Map<String, String> equivalents;
  final List<Map<String, dynamic>> findings;
  int usages = 0;
  int candidates = 0;

  void _call(String name, int offset, ArgumentList arguments) {
    if (components.contains(name)) usages++;
    final rule = switch (name) {
      'Color' => 'color',
      'EdgeInsets' => 'spacing',
      'TextStyle' => 'style',
      _ => null,
    };
    if (rule != null &&
        arguments.arguments.any((a) => _isLiteral(a.argumentExpression))) {
      _finding(rule, name, offset);
    }
    final replacement = equivalents[name];
    // A component often wraps its equivalent; suggesting itself causes recursion.
    final enclosingClass = arguments.thisOrAncestorOfType<ClassDeclaration>();
    final superclass = enclosingClass?.extendsClause?.superclass;
    final stateArguments = superclass?.typeArguments?.arguments;
    final isOwnState =
        superclass?.name.lexeme == 'State' &&
        stateArguments?.length == 1 &&
        stateArguments!.first is NamedType &&
        (stateArguments.first as NamedType).name.lexeme == replacement;
    if (replacement != null &&
        enclosingClass?.namePart.typeName.lexeme != replacement &&
        !isOwnState) {
      candidates++;
      _finding('equivalent', name, offset, replacement);
    }
  }

  bool _isLiteral(Expression expression) {
    if (expression is PrefixExpression && expression.operator.lexeme == '-') {
      return expression.operand is IntegerLiteral ||
          expression.operand is DoubleLiteral;
    }
    return expression is IntegerLiteral ||
        expression is DoubleLiteral ||
        expression is BooleanLiteral ||
        expression is SimpleStringLiteral;
  }

  void _finding(String rule, String name, int offset, [String? replacement]) {
    final location = lineInfo.getLocation(offset);
    findings.add({
      'module': module,
      'file': file,
      'line': location.lineNumber,
      'column': location.columnNumber,
      'rule': rule,
      'value': name,
      'replacement': ?replacement,
    });
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final type = node.constructorName.type;
    final prefix = type.importPrefix?.name;
    final token =
        prefix != null && prefix.lexeme[0].toUpperCase() == prefix.lexeme[0]
        ? prefix
        : type.name;
    _call(token.lexeme, token.offset, node.argumentList);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final target = node.target;
    if (target == null) {
      _call(node.methodName.name, node.methodName.offset, node.argumentList);
    } else if (target is SimpleIdentifier) {
      // `Type.named()` or `prefix.Type()`; both are identifiable by name.
      if (target.name.isNotEmpty &&
          target.name[0].toUpperCase() == target.name[0]) {
        _call(target.name, target.offset, node.argumentList);
      } else {
        _call(node.methodName.name, node.methodName.offset, node.argumentList);
      }
    } else if (target is PrefixedIdentifier) {
      _call(
        target.identifier.name,
        target.identifier.offset,
        node.argumentList,
      );
    }
    super.visitMethodInvocation(node);
  }
}
