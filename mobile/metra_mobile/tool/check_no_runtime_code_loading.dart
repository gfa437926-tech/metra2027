import 'dart:io';

/// Static guard against common runtime loading/execution of external code.
///
/// Run from mobile/metra_mobile with:
///   dart run tool/check_no_runtime_code_loading.dart
///
/// This is a guardrail, not a proof: review findings manually and also inspect
/// release artifacts and runtime network traffic before release.
void main() {
  final roots = <Directory>[
    Directory('lib'),
    Directory('android'),
    Directory('ios'),
    Directory('macos'),
    Directory('windows'),
    Directory('assets'),
    Directory('web'),
  ].where((directory) => directory.existsSync()).toList();

  if (roots.isEmpty) {
    stderr.writeln('No Flutter application source directories were found.');
    exitCode = 2;
    return;
  }

  final rules = <({String name, RegExp pattern})>[
    (
      name: 'Dart dynamic library loading',
      pattern: RegExp(r'DynamicLibrary\s*\.\s*open\s*\('),
    ),
    (
      name: 'Android dynamic class loading',
      pattern: RegExp(r'\b(?:DexClassLoader|InMemoryDexClassLoader|PathClassLoader)\s*\('),
    ),
    (
      name: 'Dart URI-based isolate code loading',
      pattern: RegExp(r'\bIsolate\s*\.\s*spawnUri\s*\('),
    ),
    (
      name: 'Native library loading',
      pattern: RegExp(r'\bSystem\s*\.\s*load(?:Library)?\s*\('),
    ),
    (
      name: 'Runtime process execution',
      pattern: RegExp(
        r'\b(?:Process\s*\.\s*(?:start|run)|Runtime\s*\.\s*getRuntime\s*\(\)\s*\.\s*exec)\s*\(',
      ),
    ),
    (
      name: 'WebView JavaScript execution',
      pattern: RegExp(r'\b(?:evaluateJavascript|runJavaScript)\s*\('),
    ),
    (
      name: 'Dynamic JavaScript module import from a remote origin',
      pattern: RegExp(r"""\bimport\s*\(\s*['"]https?://"""),
    ),
    (
      name: 'Worker script import',
      pattern: RegExp(r'\bimportScripts\s*\('),
    ),
    (
      name: 'Dynamic script element injection',
      pattern: RegExp(r"""document\s*\.\s*createElement\s*\(\s*['"]script['"]\s*\)"""),
    ),
    (
      name: 'JavaScript eval execution',
      pattern: RegExp(r'\beval\s*\('),
    ),
    (
      name: 'JavaScript Function-constructor execution',
      pattern: RegExp(r'\bnew\s+Function\s*\('),
    ),
    (
      name: 'Remote Web Worker script',
      pattern: RegExp(r"""\bnew\s+Worker\s*\(\s*['"]https?://""", caseSensitive: false),
    ),
    (
      name: 'Runtime WebAssembly compilation or instantiation',
      pattern: RegExp(
        r'\bWebAssembly\s*\.\s*(?:instantiate|instantiateStreaming|compile|compileStreaming)\s*\(',
      ),
    ),
    (
      name: 'Remote HTML script source',
      pattern: RegExp(r"""<script\b[^>]*\bsrc\s*=\s*['"]https?://""", caseSensitive: false),
    ),
    (
      name: 'Remote executable asset URL',
      pattern: RegExp(
        r'https?://[^\s\x27"<>]+\.(?:js|mjs|dart|wasm|so|dll|dylib|dex|jar|apk)(?:[?#][^\s\x27"<>]*)?',
        caseSensitive: false,
      ),
    ),
  ];

  final extensions = <String>{
    '.dart', '.kt', '.kts', '.java', '.swift', '.m', '.mm',
    '.gradle', '.xml', '.plist', '.yaml', '.yml', '.json',
    '.html', '.js', '.mjs',
  };
  final findings = <String>[];

  for (final root in roots) {
    for (final entity in root.listSync(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final path = entity.path.replaceAll('\\', '/');
      if (path.contains('/build/') ||
          path.contains('/.dart_tool/') ||
          path.contains('/Pods/') ||
          path.contains('/.gradle/')) {
        continue;
      }
      final extension = path.contains('.')
          ? path.substring(path.lastIndexOf('.')).toLowerCase()
          : '';
      if (!extensions.contains(extension)) continue;

      final lines = entity.readAsLinesSync();
      for (var index = 0; index < lines.length; index++) {
        final line = lines[index];
        for (final rule in rules) {
          if (rule.pattern.hasMatch(line)) {
            findings.add('$path:${index + 1}: ${rule.name}');
          }
        }
      }
    }
  }

  if (findings.isNotEmpty) {
    stderr.writeln('Potential runtime code-loading patterns were found:');
    for (final finding in findings) {
      stderr.writeln(' - $finding');
    }
    stderr.writeln(
      'Review each finding. If it loads or executes external code at runtime, '
      'remove it or provide an approved bundled implementation.',
    );
    exitCode = 1;
    return;
  }

  stdout.writeln(
    'No known runtime code-loading patterns were found in the scanned '
    'application source. This does not replace release-artifact and network '
    'isolation testing.',
  );
}
