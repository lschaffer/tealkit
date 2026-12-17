import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dart_mcp_core/dart_mcp_core.dart';

import '../config/llm_config_manager.dart';
import '../formatters/terminal_printer.dart';

/// Resolves an [OAuthProviderConfig] from a CLI profile name, explicit provider
/// preset (`--provider`), or default `llm.yaml` profile.
({OAuthProviderConfig provider, String label}) resolveOAuthTarget({
  String? profileArg,
  String? providerFlag,
  String configPath = 'llm.yaml',
}) {
  if (providerFlag != null && providerFlag.trim().isNotEmpty) {
    final id = providerFlag.trim();
    final preset = OAuthProviderConfig.presetFor(id);
    if (preset == null) {
      throw UsageException(
        'Unknown OAuth provider preset "$id". Supported presets: anthropic, openai.',
        'tealkit login [profile] [--provider anthropic|openai]',
      );
    }
    return (provider: preset, label: preset.displayName);
  }

  final profiles = LlmConfigManager.loadAllProfiles(configPath: configPath);
  NamedLlmProfile? selected;

  if (profileArg != null && profileArg.trim().isNotEmpty) {
    final query = profileArg.trim().toLowerCase();
    for (final p in profiles) {
      if (p.name.toLowerCase() == query) {
        selected = p;
        break;
      }
    }
    if (selected == null) {
      // Allow passing a provider preset name directly: `tealkit login anthropic`
      final preset = OAuthProviderConfig.presetFor(query);
      if (preset != null) {
        return (provider: preset, label: preset.displayName);
      }
      final available = profiles.map((p) => p.name).join(', ');
      throw UsageException(
        'Profile "$profileArg" not found in $configPath. Available profiles: $available',
        'tealkit login [profile] [--provider anthropic|openai]',
      );
    }
  } else {
    // Prefer an explicitly configured SSO profile if one exists, else the default profile.
    selected = profiles.firstWhere(
      (p) => p.config.authMethod != AuthMethod.apiKey,
      orElse: () => profiles.firstWhere(
        (p) => p.isDefault,
        orElse: () => profiles.first,
      ),
    );
  }

  final resolved = selected.config.resolvedOAuthProviderConfig ??
      OAuthProviderConfig.presetFor(selected.config.provider.name);
  if (resolved == null) {
    throw UsageException(
      'Profile "${selected.name}" (${selected.config.provider.displayName}) does not have an OAuth provider configuration. '
      'Use --provider anthropic|openai or add an `oauth:` block in llm.yaml.',
      'tealkit login [profile] [--provider anthropic|openai]',
    );
  }

  return (provider: resolved, label: '${selected.name} (${resolved.displayName})');
}

/// Best-effort launches [url] in the system default browser.
Future<void> _openBrowserUrl(String url) async {
  try {
    if (Platform.isWindows) {
      await Process.start('cmd', ['/c', 'start', '', url], runInShell: false);
    } else if (Platform.isMacOS) {
      await Process.start('open', [url]);
    } else {
      await Process.start('xdg-open', [url]);
    }
  } catch (_) {
    // Headless or browser unavailable; URL is already printed.
  }
}

String _formatExpiry(int? expiresAt) {
  if (expiresAt == null) return 'unknown';
  final dt = DateTime.fromMillisecondsSinceEpoch(expiresAt * 1000).toLocal();
  final diff = dt.difference(DateTime.now());
  final iso = dt.toIso8601String().substring(0, 19).replaceAll('T', ' ');
  if (diff.isNegative) {
    return 'expired ($iso)';
  }
  if (diff.inHours >= 24) {
    return '$iso (in ${diff.inDays}d ${diff.inHours % 24}h)';
  }
  if (diff.inMinutes >= 60) {
    return '$iso (in ${diff.inHours}h ${diff.inMinutes % 60}m)';
  }
  return '$iso (in ${diff.inMinutes}m)';
}

/// `tealkit login [profile]` — Authenticates an LLM provider via RFC 8628
/// OAuth 2.0 device-code flow and persists tokens in `~/.tealkit/auth/<provider>.json`.
class LoginCommand extends Command<void> {
  final OAuthService? _oauthServiceOverride;
  final void Function(String line)? _out;
  final Future<void> Function(String url)? _browserOpener;

  @override
  String get name => 'login';

  @override
  bool get hidden => true;

  @override
  String get description =>
      'Sign in to an LLM provider via OAuth SSO (device-code flow) and store tokens locally.';

  @override
  String get invocation => 'tealkit login [profile] [options]';

  LoginCommand({
    OAuthService? oauthService,
    void Function(String line)? out,
    Future<void> Function(String url)? browserOpener,
  })  : _oauthServiceOverride = oauthService,
        _out = out,
        _browserOpener = browserOpener {
    argParser
      ..addOption(
        'config',
        abbr: 'c',
        defaultsTo: 'llm.yaml',
        help: 'Path to llm.yaml configuration file.',
      )
      ..addOption(
        'provider',
        abbr: 'p',
        help: 'OAuth provider preset (anthropic, openai) instead of a profile name.',
      )
      ..addFlag(
        'no-browser',
        negatable: false,
        help: 'Do not automatically open the verification URL in a browser.',
      )
      ..addFlag(
        'json',
        negatable: false,
        help: 'Emit newline-delimited JSON events (used by IDE extensions).',
      )
      ..addOption(
        'timeout',
        defaultsTo: '600',
        help: 'Maximum seconds to wait for browser authorization.',
      );
  }

  void _write(String line) {
    if (_out != null) {
      _out(line);
    } else {
      stdout.writeln(line);
    }
  }

  @override
  Future<void> run() async {
    final configPath = argResults!['config'] as String;
    final providerFlag = argResults!['provider'] as String?;
    final noBrowser = argResults!['no-browser'] as bool;
    final jsonMode = argResults!['json'] as bool;
    final timeoutSecs = int.tryParse(argResults!['timeout'] as String) ?? 600;
    final profileArg =
        argResults!.rest.isNotEmpty ? argResults!.rest.first : null;

    final target = resolveOAuthTarget(
      profileArg: profileArg,
      providerFlag: providerFlag,
      configPath: configPath,
    );
    final provider = target.provider;
    final service = _oauthServiceOverride ?? OAuthService();

    if (!jsonMode) {
      _write(
        TerminalPrinter.cyan(
          'Starting OAuth SSO login for ${target.label}...',
        ),
      );
    }

    final device = await service.startDeviceCode(provider);
    final openUrl = device.verificationUrlComplete ?? device.verificationUrl;

    if (jsonMode) {
      _write(
        jsonEncode({
          'event': 'device_code',
          'provider': provider.id,
          'display_name': provider.displayName,
          'verification_url': device.verificationUrl,
          'verification_url_complete': device.verificationUrlComplete,
          'user_code': device.userCode,
          'interval_seconds': device.interval.inSeconds,
        }),
      );
    } else {
      _write('');
      _write(TerminalPrinter.bold('  1. Open this URL in your browser:'));
      _write('     ${TerminalPrinter.cyan(openUrl)}');
      if (device.userCode != null && device.userCode!.isNotEmpty) {
        _write(TerminalPrinter.bold('  2. Enter verification code:'));
        _write('     ${TerminalPrinter.green(device.userCode!)}');
      }
      _write('');
      _write(
        TerminalPrinter.dim(
          'Waiting for authorization (polling every ${device.interval.inSeconds}s)...',
        ),
      );
    }

    if (!noBrowser && !jsonMode) {
      await (_browserOpener ?? _openBrowserUrl)(openUrl);
    }

    final tokens = await service.pollForToken(
      provider,
      device,
      timeout: Duration(seconds: timeoutSecs.clamp(5, 1800)),
      onStatus: (status) {
        if (jsonMode) {
          _write(jsonEncode({'event': 'status', 'status': status}));
        } else if (status == 'slow_down') {
          _write(TerminalPrinter.dim('  Provider requested slower polling...'));
        }
      },
    );

    if (jsonMode) {
      _write(
        jsonEncode({
          'event': 'authenticated',
          'provider': provider.id,
          'display_name': provider.displayName,
          'expires_at': tokens.expiresAt,
          'has_refresh_token':
              tokens.refreshToken != null && tokens.refreshToken!.isNotEmpty,
        }),
      );
    } else {
      _write(
        TerminalPrinter.green(
          '✓ Signed in to ${provider.displayName} (provider: ${provider.id}).',
        ),
      );
      _write(
        TerminalPrinter.dim(
          '  Token expires: ${_formatExpiry(tokens.expiresAt)}',
        ),
      );
    }
  }
}

/// `tealkit logout [profile]` — Removes persisted OAuth tokens for a provider.
class LogoutCommand extends Command<void> {
  final OAuthService? _oauthServiceOverride;
  final TokenStore? _tokenStoreOverride;
  final void Function(String line)? _out;

  @override
  String get name => 'logout';

  @override
  bool get hidden => true;

  @override
  String get description =>
      'Sign out and remove stored OAuth SSO tokens for a profile or provider.';

  @override
  String get invocation => 'tealkit logout [profile] [options]';

  LogoutCommand({
    OAuthService? oauthService,
    TokenStore? tokenStore,
    void Function(String line)? out,
  })  : _oauthServiceOverride = oauthService,
        _tokenStoreOverride = tokenStore,
        _out = out {
    argParser
      ..addOption(
        'config',
        abbr: 'c',
        defaultsTo: 'llm.yaml',
        help: 'Path to llm.yaml configuration file.',
      )
      ..addOption(
        'provider',
        abbr: 'p',
        help: 'OAuth provider id (anthropic, openai, oidc) to clear.',
      )
      ..addFlag(
        'all',
        negatable: false,
        help: 'Remove stored tokens for all configured and preset OAuth providers.',
      )
      ..addFlag(
        'json',
        negatable: false,
        help: 'Emit JSON output.',
      );
  }

  void _write(String line) {
    if (_out != null) {
      _out(line);
    } else {
      stdout.writeln(line);
    }
  }

  @override
  Future<void> run() async {
    final configPath = argResults!['config'] as String;
    final providerFlag = argResults!['provider'] as String?;
    final clearAll = argResults!['all'] as bool;
    final jsonMode = argResults!['json'] as bool;
    final profileArg =
        argResults!.rest.isNotEmpty ? argResults!.rest.first : null;

    final store = _tokenStoreOverride ??
        _oauthServiceOverride?.store ??
        createDefaultTokenStore();
    final service = _oauthServiceOverride ?? OAuthService(tokenStore: store);

    if (clearAll) {
      final ids = <String>{'anthropic', 'openai', 'oidc'};
      for (final p in LlmConfigManager.loadAllProfiles(configPath: configPath)) {
        final cfg = p.config.resolvedOAuthProviderConfig;
        if (cfg != null) ids.add(cfg.id);
        if (p.config.oauthProviderId != null &&
            p.config.oauthProviderId!.trim().isNotEmpty) {
          ids.add(p.config.oauthProviderId!.trim());
        }
      }
      for (final id in ids) {
        await store.delete(id);
      }
      if (jsonMode) {
        _write(jsonEncode({'event': 'logged_out', 'providers': ids.toList()}));
      } else {
        _write(
          TerminalPrinter.green(
            '✓ Cleared stored OAuth tokens for: ${ids.join(', ')}.',
          ),
        );
      }
      return;
    }

    final target = resolveOAuthTarget(
      profileArg: profileArg,
      providerFlag: providerFlag,
      configPath: configPath,
    );
    await service.logout(target.provider);

    if (jsonMode) {
      _write(
        jsonEncode({
          'event': 'logged_out',
          'provider': target.provider.id,
        }),
      );
    } else {
      _write(
        TerminalPrinter.green(
          '✓ Signed out of ${target.provider.displayName} (${target.provider.id}).',
        ),
      );
    }
  }
}

/// `tealkit auth status` — Displays auth method and OAuth token status per profile.
class AuthStatusSubcommand extends Command<void> {
  final TokenStore? _tokenStoreOverride;
  final void Function(String line)? _out;

  @override
  String get name => 'status';

  @override
  String get description =>
      'Show authentication method and OAuth token status for all LLM profiles.';

  AuthStatusSubcommand({
    TokenStore? tokenStore,
    void Function(String line)? out,
  })  : _tokenStoreOverride = tokenStore,
        _out = out {
    argParser
      ..addOption(
        'config',
        abbr: 'c',
        defaultsTo: 'llm.yaml',
        help: 'Path to llm.yaml configuration file.',
      )
      ..addFlag(
        'json',
        negatable: false,
        help: 'Emit JSON output.',
      );
  }

  void _write(String line) {
    if (_out != null) {
      _out(line);
    } else {
      stdout.writeln(line);
    }
  }

  @override
  Future<void> run() async {
    final configPath = argResults!['config'] as String;
    final jsonMode = argResults!['json'] as bool;
    final store = _tokenStoreOverride ?? createDefaultTokenStore();
    final profiles = LlmConfigManager.loadAllProfiles(configPath: configPath);

    final rows = <Map<String, dynamic>>[];

    for (final p in profiles) {
      final cfg = p.config;
      final oauthCfg = cfg.resolvedOAuthProviderConfig;
      final oauthId = oauthCfg?.id ?? cfg.oauthProviderId;
      StoredTokens? tokens;
      if (oauthId != null && oauthId.isNotEmpty) {
        tokens = await store.load(oauthId);
      }

      String tokenStatus;
      if (cfg.authMethod == AuthMethod.apiKey) {
        final hasKey = cfg.apiKey.trim().isNotEmpty &&
            !cfg.apiKey.trim().startsWith(r'${');
        tokenStatus = hasKey
            ? 'api_key configured'
            : (cfg.provider == LlmProvider.ollama ||
                    cfg.provider == LlmProvider.embedded)
                ? 'no auth required'
                : 'api_key missing';
      } else if (tokens == null) {
        tokenStatus = 'not signed in';
      } else if (tokens.isExpired) {
        tokenStatus =
            (tokens.refreshToken != null && tokens.refreshToken!.isNotEmpty)
                ? 'expired (refreshable)'
                : 'expired';
      } else {
        tokenStatus = 'authenticated';
      }

      rows.add({
        'name': p.name,
        'default': p.isDefault,
        'provider': cfg.provider.name,
        'model': cfg.model,
        'auth_method': cfg.authMethod.configKey,
        'oauth_provider': oauthId,
        'status': tokenStatus,
        'expires_at': tokens?.expiresAt,
        'has_refresh_token':
            tokens?.refreshToken != null && tokens!.refreshToken!.isNotEmpty,
      });
    }

    if (jsonMode) {
      _write(
        jsonEncode({
          'profiles': rows,
          'token_store_dir': store is FileTokenStore ? store.baseDir : null,
        }),
      );
      return;
    }

    _write(TerminalPrinter.bold('TealKit Auth Status'));
    if (store is FileTokenStore) {
      _write(TerminalPrinter.dim('Token store: ${store.baseDir}'));
    }
    _write('');

    for (final row in rows) {
      final marker = row['default'] == true ? '*' : ' ';
      final name = (row['name'] as String).padRight(16);
      final authMethod = (row['auth_method'] as String).padRight(18);
      final status = row['status'] as String;
      final expiresAt = row['expires_at'] as int?;
      final coloredStatus = switch (status) {
        'authenticated' || 'api_key configured' || 'no auth required' =>
          TerminalPrinter.green(status),
        'expired (refreshable)' => TerminalPrinter.yellow(status),
        _ => TerminalPrinter.red(status),
      };
      final expSuffix = (row['auth_method'] != 'api_key' && expiresAt != null)
          ? ' • expires: ${_formatExpiry(expiresAt)}'
          : '';
      _write('  $marker $name  $authMethod  $coloredStatus$expSuffix');
    }
  }
}

/// `tealkit auth <status|login|logout>` parent command.
class AuthCommand extends Command<void> {
  @override
  String get name => 'auth';

  @override
  bool get hidden => true;

  @override
  String get description =>
      'Inspect OAuth SSO status or sign in/out of configured LLM providers.';

  AuthCommand({
    OAuthService? oauthService,
    TokenStore? tokenStore,
    void Function(String line)? out,
    Future<void> Function(String url)? browserOpener,
  }) {
    addSubcommand(AuthStatusSubcommand(tokenStore: tokenStore, out: out));
    addSubcommand(
      LoginCommand(
        oauthService: oauthService,
        out: out,
        browserOpener: browserOpener,
      ),
    );
    addSubcommand(
      LogoutCommand(
        oauthService: oauthService,
        tokenStore: tokenStore,
        out: out,
      ),
    );
  }
}
