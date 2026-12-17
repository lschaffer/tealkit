import 'dart:io';
import 'package:dart_mcp_core/dart_mcp_core.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';
import 'env_loader.dart';
import 'global_config.dart';

/// Configuration managing human-in-the-loop tool approvals.
class ToolPermissionSettings {
  bool autoApproveRead;
  bool autoApproveWrite;
  bool autoApproveDelete;
  bool autoApproveExecute;
  bool autoApproveNetwork;

  ToolPermissionSettings({
    this.autoApproveRead = true,
    this.autoApproveWrite = false,
    this.autoApproveDelete = false,
    this.autoApproveExecute = false,
    this.autoApproveNetwork = false,
  });

  /// Checks if a tool risk level is auto-approved under current settings.
  bool isAutoApproved(ToolRiskLevel risk) {
    return switch (risk) {
      ToolRiskLevel.read => autoApproveRead,
      ToolRiskLevel.write => autoApproveWrite,
      ToolRiskLevel.delete => autoApproveDelete,
      ToolRiskLevel.execute => autoApproveExecute,
      ToolRiskLevel.network => autoApproveNetwork,
    };
  }

  /// Path to persistent permissions configuration in user home or workspace.
  static String get defaultStoragePath {
    return p.join(GlobalConfigLocator.effectiveConfigDir, 'permissions.yaml');
  }

  /// Load permissions from config.yaml (permissions section) or permissions.yaml fallback.
  static ToolPermissionSettings load([String? customPath]) {
    try {
      final cfgFile = GlobalConfigLocator.resolveConfigFile('config.yaml');
      if (cfgFile.existsSync()) {
        final rawCfg = cfgFile.readAsStringSync();
        final doc = loadYaml(rawCfg);
        if (doc is Map && doc['permissions'] is Map) {
          final pMap = doc['permissions'] as Map;
          return ToolPermissionSettings(
            autoApproveRead: (pMap['auto_approve_read'] as bool?) ?? true,
            autoApproveWrite: (pMap['auto_approve_write'] as bool?) ?? false,
            autoApproveDelete: (pMap['auto_approve_delete'] as bool?) ?? false,
            autoApproveExecute: (pMap['auto_approve_execute'] as bool?) ?? false,
            autoApproveNetwork: (pMap['auto_approve_network'] as bool?) ?? false,
          );
        }
      }
    } catch (_) {}

    final path = customPath ?? defaultStoragePath;
    final file = File(path);
    if (!file.existsSync()) {
      return ToolPermissionSettings();
    }

    try {
      final raw = file.readAsStringSync();
      final substituted = EnvLoader.substitute(raw, file.parent);
      final yaml = loadYaml(substituted) as YamlMap?;
      if (yaml == null) return ToolPermissionSettings();

      return ToolPermissionSettings(
        autoApproveRead: (yaml['auto_approve_read'] as bool?) ?? true,
        autoApproveWrite: (yaml['auto_approve_write'] as bool?) ?? false,
        autoApproveDelete: (yaml['auto_approve_delete'] as bool?) ?? false,
        autoApproveExecute: (yaml['auto_approve_execute'] as bool?) ?? false,
        autoApproveNetwork: (yaml['auto_approve_network'] as bool?) ?? false,
      );
    } catch (_) {
      return ToolPermissionSettings();
    }
  }

  /// Save permissions to YAML storage file and sync with config.yaml if present.
  void save([String? customPath]) {
    final path = customPath ?? defaultStoragePath;
    final file = File(path);
    try {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync('''# TealKit Human-in-the-loop Tool Approval Settings
auto_approve_read: $autoApproveRead
auto_approve_write: $autoApproveWrite
auto_approve_delete: $autoApproveDelete
auto_approve_execute: $autoApproveExecute
auto_approve_network: $autoApproveNetwork
''');
    } catch (_) {}

    // Also keep config.yaml permissions section in sync so load() sees updated values
    try {
      final cfgFile = GlobalConfigLocator.resolveConfigFile('config.yaml');
      if (cfgFile.existsSync()) {
        var content = cfgFile.readAsStringSync();
        content = _replaceYamlBoolKey(content, 'auto_approve_read', autoApproveRead);
        content = _replaceYamlBoolKey(content, 'auto_approve_write', autoApproveWrite);
        content = _replaceYamlBoolKey(content, 'auto_approve_delete', autoApproveDelete);
        content = _replaceYamlBoolKey(content, 'auto_approve_execute', autoApproveExecute);
        content = _replaceYamlBoolKey(content, 'auto_approve_network', autoApproveNetwork);
        cfgFile.writeAsStringSync(content);
      }
    } catch (_) {}
  }

  static String _replaceYamlBoolKey(String yamlText, String key, bool value) {
    final pattern = RegExp('^(\\s*$key\\s*:\\s*)(true|false)', multiLine: true);
    if (pattern.hasMatch(yamlText)) {
      return yamlText.replaceFirstMapped(pattern, (m) => '${m.group(1)}$value');
    }
    return yamlText;
  }
}
