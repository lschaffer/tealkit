import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dart_mcp_core/dart_mcp_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tealkit_cli/tealkit_cli.dart';
import 'package:test/test.dart';

void main() {
  group('LlmConfigManager SSO / OAuth parsing', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('tealkit_sso_cfg_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('parses auth: sso, auth: oauth_device_code, and custom OIDC config', () {
      final yamlFile = File('${tempDir.path}/llm.yaml');
      yamlFile.writeAsStringSync('''
default: claude-sso
llms:
  - name: claude-sso
    provider: claude
    model: claude-sonnet-4-6
    auth: sso

  - name: openai-sso
    provider: openai
    model: gpt-5.2
    auth: oauth_device_code

  - name: corp-oidc
    provider: openai_compatible
    model: corp-llm
    base_url: https://llm.corp.internal/v1
    auth: oauth_device_code
    oauth_provider: corp
    oauth:
      client_id: tealkit-corp
      issuer: https://sso.corp.internal
      scopes: [openid, profile, inference]

  - name: static-key
    provider: openai
    model: gpt-4o-mini
    api_key: sk-test-123
''');

      final profiles = LlmConfigManager.loadAllProfiles(configPath: yamlFile.path);
      expect(profiles, hasLength(4));

      final claude = profiles.firstWhere((p) => p.name == 'claude-sso');
      expect(claude.isDefault, isTrue);
      expect(claude.config.authMethod, AuthMethod.oauthDeviceCode);
      expect(claude.config.oauthProviderId, 'anthropic');
      expect(claude.config.resolvedOAuthProviderConfig?.id, 'anthropic');

      final openai = profiles.firstWhere((p) => p.name == 'openai-sso');
      expect(openai.config.authMethod, AuthMethod.oauthDeviceCode);
      expect(openai.config.oauthProviderId, 'openai');
      expect(openai.config.resolvedOAuthProviderConfig?.id, 'openai');

      final oidc = profiles.firstWhere((p) => p.name == 'corp-oidc');
      expect(oidc.config.authMethod, AuthMethod.oauthDeviceCode);
      expect(oidc.config.oauthProviderId, 'corp');
      expect(oidc.config.oauthConfig, isNotNull);
      expect(oidc.config.oauthConfig!.id, 'corp');
      expect(oidc.config.oauthConfig!.clientId, 'tealkit-corp');
      expect(oidc.config.oauthConfig!.deviceAuthUrl, 'https://sso.corp.internal/device/code');
      expect(oidc.config.oauthConfig!.tokenUrl, 'https://sso.corp.internal/token');
      expect(oidc.config.oauthConfig!.scopes, ['openid', 'profile', 'inference']);

      final staticKey = profiles.firstWhere((p) => p.name == 'static-key');
      expect(staticKey.config.authMethod, AuthMethod.apiKey);
      expect(staticKey.config.oauthProviderId, isNull);
    });
  });

  group('tealkit login / logout / auth status commands', () {
    late Directory tempDir;
    late File llmYaml;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('tealkit_sso_cmd_');
      llmYaml = File('${tempDir.path}/llm.yaml');
      llmYaml.writeAsStringSync('''
default: claude-sso
llms:
  - name: claude-sso
    provider: claude
    model: claude-sonnet-4-6
    auth: sso
  - name: openai-key
    provider: openai
    model: gpt-5.2
    api_key: sk-static-demo
''');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('login --json runs device-code flow, persists token, auth status reports authenticated, logout clears it', () async {
      final tokenStore = InMemoryTokenStore();
      int pollCalls = 0;

      final mockClient = MockClient((request) async {
        if (request.url.toString() == OAuthProviderConfig.anthropic.deviceAuthUrl) {
          return http.Response(
            jsonEncode({
              'device_code': 'dev-code-xyz',
              'user_code': 'ABCD-1234',
              'verification_uri': 'https://claude.ai/activate',
              'verification_uri_complete': 'https://claude.ai/activate?user_code=ABCD-1234',
              'interval': 1,
            }),
            200,
          );
        }
        if (request.url.toString() == OAuthProviderConfig.anthropic.tokenUrl) {
          pollCalls++;
          if (pollCalls == 1) {
            return http.Response(jsonEncode({'error': 'authorization_pending'}), 400);
          }
          return http.Response(
            jsonEncode({
              'access_token': 'oauth-access-token-999',
              'refresh_token': 'oauth-refresh-token-888',
              'token_type': 'Bearer',
              'expires_in': 3600,
            }),
            200,
          );
        }
        return http.Response('not found', 404);
      });

      final oauthService = OAuthService(
        client: mockClient,
        tokenStore: tokenStore,
        delay: (_) async {},
      );

      final loginOutput = <String>[];
      final runner = CommandRunner<void>('tealkit', 'test')
        ..addCommand(
          LoginCommand(
            oauthService: oauthService,
            out: loginOutput.add,
            browserOpener: (_) async {},
          ),
        )
        ..addCommand(
          LogoutCommand(
            oauthService: oauthService,
            tokenStore: tokenStore,
            out: loginOutput.add,
          ),
        )
        ..addCommand(
          AuthCommand(
            oauthService: oauthService,
            tokenStore: tokenStore,
            out: loginOutput.add,
            browserOpener: (_) async {},
          ),
        );

      // 1. Login via --json
      await runner.run(['login', 'claude-sso', '--config', llmYaml.path, '--json', '--no-browser']);

      final events = loginOutput.map((l) => jsonDecode(l) as Map<String, dynamic>).toList();
      expect(events.any((e) => e['event'] == 'device_code' && e['user_code'] == 'ABCD-1234'), isTrue);
      expect(events.any((e) => e['event'] == 'authenticated' && e['provider'] == 'anthropic'), isTrue);

      final stored = await tokenStore.load('anthropic');
      expect(stored, isNotNull);
      expect(stored!.accessToken, 'oauth-access-token-999');
      expect(stored.refreshToken, 'oauth-refresh-token-888');

      // 2. Auth status reports authenticated for claude-sso and api_key configured for openai-key
      loginOutput.clear();
      await runner.run(['auth', 'status', '--config', llmYaml.path, '--json']);
      final statusJson = jsonDecode(loginOutput.single) as Map<String, dynamic>;
      final profiles = (statusJson['profiles'] as List).cast<Map<String, dynamic>>();
      final claudeRow = profiles.firstWhere((r) => r['name'] == 'claude-sso');
      final openaiRow = profiles.firstWhere((r) => r['name'] == 'openai-key');
      expect(claudeRow['auth_method'], 'oauth_device_code');
      expect(claudeRow['status'], 'authenticated');
      expect(openaiRow['auth_method'], 'api_key');
      expect(openaiRow['status'], 'api_key configured');

      // 3. Logout removes token and auth status reports not signed in
      loginOutput.clear();
      await runner.run(['logout', 'claude-sso', '--config', llmYaml.path, '--json']);
      expect(await tokenStore.load('anthropic'), isNull);

      loginOutput.clear();
      await runner.run(['auth', 'status', '--config', llmYaml.path, '--json']);
      final afterLogout = jsonDecode(loginOutput.single) as Map<String, dynamic>;
      final afterRow = (afterLogout['profiles'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere((r) => r['name'] == 'claude-sso');
      expect(afterRow['status'], 'not signed in');
    });
  });
}
