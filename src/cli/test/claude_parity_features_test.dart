import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tealkit_cli/src/config/cli_config.dart';
import 'package:tealkit_cli/src/engine/checkpoint_manager.dart';

void main() {
  group('PermissionRulesConfig', () {
    test('enforces deny > ask > allow precedence and Claude-style aliases', () {
      const rules = PermissionRulesConfig(
        allow: [
          'terminal_exec(git status:*)',
          'Bash(dotnet test:*)',
          'Read(//c/projects/shared/**)',
        ],
        ask: ['terminal_exec(git push:*)'],
        deny: ['terminal_exec(rm -rf:*)', 'fs_write_file(*.g.dart)'],
      );

      final r1 = rules.evaluate('terminal_exec', {'command': 'git status --short'});
      expect(r1?.decision, PermissionRuleDecision.allow);

      final r2 = rules.evaluate('terminal_exec', {'command': 'dotnet test ./App.sln'});
      expect(r2?.decision, PermissionRuleDecision.allow);

      final r3 = rules.evaluate('terminal_exec', {'command': 'git push origin main'});
      expect(r3?.decision, PermissionRuleDecision.ask);

      final r4 = rules.evaluate('terminal_exec', {'command': 'rm -rf /tmp/test'});
      expect(r4?.decision, PermissionRuleDecision.deny);

      final r5 = rules.evaluate('fs_write_file', {'path': 'model.g.dart'});
      expect(r5?.decision, PermissionRuleDecision.deny);

      final r6 = rules.evaluate('fs_read_file', {'path': r'C:\projects\shared\lib\a.dart'});
      expect(r6?.decision, PermissionRuleDecision.allow);

      final r7 = rules.evaluate('terminal_exec', {'command': 'echo hello'});
      expect(r7, isNull);
    });
  });

  group('LifecycleHooksRunner', () {
    test('blocks PreToolUse when hook exits with code 2', () async {
      final tmp = Directory.systemTemp.createTempSync('tealkit_hook_test_');
      try {
        final cmd = Platform.isWindows
            ? 'echo blocked by policy && exit /b 2'
            : 'echo blocked by policy && exit 2';
        final res = await LifecycleHooksRunner.runHooks(
          eventName: 'PreToolUse',
          hooks: [LifecycleHookEntry(matcher: 'fs_write_file|fs_replace_text', command: cmd)],
          toolName: 'fs_write_file',
          parameters: {'path': 'foo.dart'},
          workspaceDir: tmp.path,
          targetPath: 'foo.dart',
        );
        expect(res.blocked, isTrue);
        expect(res.exitCode, 2);
        expect(res.output, contains('blocked by policy'));
      } finally {
        tmp.deleteSync(recursive: true);
      }
    });
  });

  group('TurnCheckpointManager', () {
    test('snapshots and rewinds modified and newly created files across turns', () {
      final tmp = Directory.systemTemp.createTempSync('tealkit_cp_test_');
      try {
        final existing = File(p.join(tmp.path, 'app.dart'));
        existing.writeAsStringSync('v0');
        final created = File(p.join(tmp.path, 'new_file.dart'));

        final mgr = TurnCheckpointManager(workspaceDir: tmp.path);

        // Turn 1: edits existing v0 -> v1
        mgr.beginTurn(turnId: 't1', historyIndexBeforeTurn: 0, promptText: 'Edit app');
        mgr.snapshotFileBeforeEdit('t1', existing.path);
        existing.writeAsStringSync('v1');
        // Second edit in same turn must keep v0 snapshot
        mgr.snapshotFileBeforeEdit('t1', existing.path);
        existing.writeAsStringSync('v1b');
        mgr.finalizeTurn('t1');

        // Turn 2: edits existing v1b -> v2 and creates new_file.dart
        mgr.beginTurn(turnId: 't2', historyIndexBeforeTurn: 2, promptText: 'Add new file');
        mgr.snapshotFileBeforeEdit('t2', existing.path);
        existing.writeAsStringSync('v2');
        mgr.snapshotFileBeforeEdit('t2', created.path);
        created.writeAsStringSync('created');
        mgr.finalizeTurn('t2');

        expect(mgr.listCheckpoints().length, 2);

        // Rewind to turn 1 -> restores existing to v0 and deletes new_file.dart
        final rewound = mgr.rewindToTurn('t1');
        expect(rewound, isNotNull);
        expect(rewound!.historyIndex, 0);
        expect(rewound.checkpointsRolledBack, 2);
        expect(existing.readAsStringSync(), 'v0');
        expect(created.existsSync(), isFalse);
        expect(mgr.listCheckpoints(), isEmpty);
      } finally {
        tmp.deleteSync(recursive: true);
      }
    });
  });

  group('CliConfig permission_rules & hooks round-trip', () {
    test('saves and loads permission_rules and hooks cleanly', () {
      final tmp = Directory.systemTemp.createTempSync('tealkit_cfg_rules_');
      try {
        final cfgPath = p.join(tmp.path, 'config.yaml');
        final cfg = CliConfig(
          permissionRules: const PermissionRulesConfig(
            allow: ['terminal_exec(git status:*)'],
            ask: ['terminal_exec(git push:*)'],
            deny: ['terminal_exec(rm -rf:*)'],
          ),
          hooks: const LifecycleHooksConfig(
            preToolUse: [
              LifecycleHookEntry(
                matcher: 'fs_write_file',
                command: 'echo pre',
                timeoutSeconds: 15,
              ),
            ],
            postToolUse: [
              LifecycleHookEntry(
                matcher: 'fs_write_file|fs_replace_text',
                command: 'dart format %TEALKIT_TOOL_PATH%',
              ),
            ],
          ),
        );
        cfg.save(configPath: cfgPath);

        final loaded = CliConfig.load(configPath: cfgPath);
        expect(loaded.permissionRules.allow, ['terminal_exec(git status:*)']);
        expect(loaded.permissionRules.ask, ['terminal_exec(git push:*)']);
        expect(loaded.permissionRules.deny, ['terminal_exec(rm -rf:*)']);
        expect(loaded.hooks.preToolUse.length, 1);
        expect(loaded.hooks.preToolUse.first.matcher, 'fs_write_file');
        expect(loaded.hooks.postToolUse.length, 1);
        expect(loaded.hooks.postToolUse.first.command, contains('dart format'));
      } finally {
        tmp.deleteSync(recursive: true);
      }
    });
  });
}
