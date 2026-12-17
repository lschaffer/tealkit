import 'package:args/command_runner.dart';

import 'src/commands/auth_command.dart';
import 'src/commands/auto_discover_command.dart';
import 'src/commands/chat_command.dart';
import 'src/commands/code_command.dart';
import 'src/commands/mcp_command.dart';
import 'src/commands/prompt_command.dart';
import 'src/commands/rpc_command.dart';
import 'src/commands/rag_command.dart';
import 'src/commands/server_command.dart';
import 'src/commands/skill_command.dart';
import 'src/commands/workflow_command.dart';

export 'src/commands/agent_command.dart';
export 'src/commands/auth_command.dart';
export 'src/commands/auto_discover_command.dart';
export 'src/commands/chat_command.dart';
export 'src/commands/code_command.dart';
export 'src/commands/mcp_command.dart';
export 'src/commands/prompt_command.dart';
export 'src/commands/rpc_command.dart';
export 'src/engine/rpc_engine.dart';
export 'src/commands/rag_command.dart';
export 'src/commands/server_command.dart';
export 'src/commands/skill_command.dart';
export 'src/commands/workflow_command.dart';
export 'src/config/cli_config.dart';
export 'src/config/env_loader.dart';
export 'src/config/global_config.dart';
export 'src/config/llm_config_manager.dart';
export 'src/config/permission_settings.dart';
export 'src/config/server_config.dart';
export 'src/engine/mcp_manager_helper.dart';
export 'src/engine/session_manager.dart';
export 'src/engine/skill_runner.dart';
export 'src/engine/token_usage_tracker.dart';
export 'src/engine/windows_dll_helper.dart';
export 'src/formatters/terminal_printer.dart';
export 'src/mcp/mcp_config_installer.dart';
export 'src/rag/rag_config.dart';
export 'src/rag/rag_database.dart';
export 'src/rag/rag_service.dart';

/// Constructs the primary [CommandRunner] for TealKit CLI.
CommandRunner<void> buildTealKitCommandRunner() {
  final runner = CommandRunner<void>(
    'tealkit',
    'TealKit CLI — Server orchestration, auto-discovery, and direct AgentSkill execution.',
  );

  runner.addCommand(ServerCommand());
  runner.addCommand(PingCommand());
  runner.addCommand(AutoDiscoverCommand());
  runner.addCommand(WorkflowCommand());
  runner.addCommand(SkillCommand());
  runner.addCommand(PromptCommand());
  runner.addCommand(ChatCommand());
  runner.addCommand(CodeCommand());
  runner.addCommand(RpcCommand());
  runner.addCommand(McpCommand());
  runner.addCommand(DirectMcpServeCommand());
  runner.addCommand(RagCommand());
  runner.addCommand(LoginCommand());
  runner.addCommand(LogoutCommand());
  runner.addCommand(AuthCommand());

  return runner;
}
