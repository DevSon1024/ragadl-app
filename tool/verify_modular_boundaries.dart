import 'dart:io';

void main() {
  final violations = <String>[];

  final libDir = Directory('lib');
  if (!libDir.existsSync()) {
    stderr.writeln('ERROR: Must be run from the repository root (lib/ not found).');
    exitCode = 2;
    return;
  }

  for (final entity in libDir.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final normalizedPath = entity.path.replaceAll('\\', '/');
    final content = _readFileSafely(entity);
    if (content == null) continue;

    final importsDiscoveryImpl =
        RegExp(r'''import\s+['"]package:discovery_impl/''').hasMatch(content);

    if (normalizedPath == 'lib/main_downloader.dart' && importsDiscoveryImpl) {
      violations.add('$normalizedPath must not import package:discovery_impl');
    } else if (normalizedPath != 'lib/main_full.dart' && importsDiscoveryImpl) {
      violations.add(
        '$normalizedPath imports package:discovery_impl (only lib/main_full.dart may import it)',
      );
    }
  }

  for (final pkg in [
    'packages/discovery_api',
    'packages/discovery_noop',
    'packages/discovery_impl',
  ]) {
    final pkgDir = Directory(pkg);
    if (!pkgDir.existsSync()) continue;
    for (final entity in pkgDir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final normalizedPath = entity.path.replaceAll('\\', '/');
      final content = _readFileSafely(entity);
      if (content == null) continue;

      if (RegExp(r'''import\s+['"]package:ragadl/''').hasMatch(content)) {
        violations.add(
          '$normalizedPath imports package:ragadl/ (circular dependency forbidden)',
        );
      }
    }
  }

  if (violations.isNotEmpty) {
    stderr.writeln('Modular boundary check FAILED:');
    for (final v in violations) {
      stderr.writeln('  - $v');
    }
    exitCode = 1;
    return;
  }

  stdout.writeln('Modular boundary check PASSED (0 violations).');
}

String? _readFileSafely(File file) {
  try {
    return file.readAsStringSync();
  } on FileSystemException catch (e) {
    stderr.writeln('Warning: Could not read ${file.path}: $e');
    return null;
  }
}
