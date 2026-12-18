import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tealkit_cli/src/config/cli_config.dart';
import 'package:test/test.dart';

void main() {
  group('AllowedFolder & TempDir Scoping', () {
    test('permits active workspace and tempDir Read/Write, enforces Read-Only allowed folder', () {
      final allowed = [
        AllowedFolder(path: r'C:\projects\shared_rw', allowWrite: true),
        AllowedFolder(path: r'D:\specs\readonly', allowWrite: false),
      ];
      const ws = r'C:\projects\my_app';
      const scratch = r'C:\temp\tealkit';

      expect(
        AllowedFolder.validateAccess(
          targetPath: r'C:\projects\my_app\lib\main.dart',
          allowedFolders: allowed,
          fallbackWorkspaceDir: ws,
          isWrite: true,
          tempDir: scratch,
        ),
        isNull,
      );
      expect(
        AllowedFolder.validateAccess(
          targetPath: r'C:\temp\tealkit\scratch_build.log',
          allowedFolders: allowed,
          fallbackWorkspaceDir: ws,
          isWrite: true,
          tempDir: scratch,
        ),
        isNull,
      );
      expect(
        AllowedFolder.validateAccess(
          targetPath: r'C:\projects\shared_rw\util.dart',
          allowedFolders: allowed,
          fallbackWorkspaceDir: ws,
          isWrite: true,
          tempDir: scratch,
        ),
        isNull,
      );
      expect(
        AllowedFolder.validateAccess(
          targetPath: r'D:\specs\readonly\spec.md',
          allowedFolders: allowed,
          fallbackWorkspaceDir: ws,
          isWrite: false,
          tempDir: scratch,
        ),
        isNull,
      );
      expect(
        AllowedFolder.validateAccess(
          targetPath: r'D:\specs\readonly\spec.md',
          allowedFolders: allowed,
          fallbackWorkspaceDir: ws,
          isWrite: true,
          tempDir: scratch,
        ),
        contains('Write Permission Denied'),
      );
      expect(
        AllowedFolder.validateAccess(
          targetPath: r'C:\Windows\System32\drivers\etc\hosts',
          allowedFolders: allowed,
          fallbackWorkspaceDir: ws,
          isWrite: false,
          tempDir: scratch,
        ),
        contains('Access Denied'),
      );
    });

    test('blocks sibling prefix collision (e.g. my_app_other)', () {
      expect(
        AllowedFolder.validateAccess(
          targetPath: r'C:\projects\my_app_other\secret.txt',
          allowedFolders: const [],
          fallbackWorkspaceDir: r'C:\projects\my_app',
          isWrite: false,
          tempDir: r'C:\temp\tealkit',
        ),
        contains('Access Denied'),
      );
    });

    test('extractPathFromArguments ignores fs_grep regex patterns', () {
      expect(
        AllowedFolder.extractPathFromArguments('fs_grep', {'pattern': 'https://example.com/v1'}),
        isNull,
      );
      expect(
        AllowedFolder.extractPathFromArguments('fs_grep', {'pattern': 'TODO', 'directory': r'C:\projects\other'}),
        equals(r'C:\projects\other'),
      );
    });
  });

  group('Git Bash Detection & Config Persistence', () {
    test('detectGitBashOnWindows prefers git-bash when git bash is on PATH and falls back to powershell', () {
      final detected = CliConfig.defaultTerminalShellForPlatform(
        operatingSystem: 'windows',
        environment: {'PATH': r'C:\Program Files\Git\cmd;C:\Windows\System32'},
        fileExists: (fp) =>
            fp.toLowerCase() == r'c:\program files\git\cmd\git.exe' ||
            fp.toLowerCase() == r'c:\program files\git\bin\bash.exe',
      );
      expect(detected, equals('git-bash'));

      final fallback = CliConfig.defaultTerminalShellForPlatform(
        operatingSystem: 'windows',
        environment: {'PATH': r'C:\Windows\System32'},
        fileExists: (_) => false,
      );
      expect(fallback, equals('powershell'));
    });

    test('CliConfig persists tempDir, allowedFolders, outsideWorkspaceAccess, and terminalShell', () {
      final tmp = Directory.systemTemp.createTempSync('tealkit_cfg_test_');
      try {
        final cfgPath = p.join(tmp.path, 'config.yaml');
        final cfg = CliConfig(
          terminalShell: 'git-bash',
          tempDir: r'C:\temp\tealkit_custom',
          outsideWorkspaceAccess: 'deny',
          allowedFolders: [
            AllowedFolder(path: r'C:\projects\shared', allowWrite: true),
            AllowedFolder(path: r'D:\docs', allowWrite: false),
          ],
        );
        cfg.save(configPath: cfgPath);

        final loaded = CliConfig.load(configPath: cfgPath);
        expect(loaded.terminalShell, equals('git-bash'));
        expect(loaded.tempDir, equals(r'C:\temp\tealkit_custom'));
        expect(loaded.outsideWorkspaceAccess, equals('deny'));
        expect(loaded.allowedFolders.length, equals(2));
        expect(loaded.allowedFolders[0].path, equals(r'C:\projects\shared'));
        expect(loaded.allowedFolders[0].allowWrite, isTrue);
        expect(loaded.allowedFolders[1].path, equals(r'D:\docs'));
        expect(loaded.allowedFolders[1].allowWrite, isFalse);
      } finally {
        try {
          tmp.deleteSync(recursive: true);
        } catch (_) {}
      }
    });
  });
}
