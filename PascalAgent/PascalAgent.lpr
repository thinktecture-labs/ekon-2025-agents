program PascalAgent;

{
  EKON 2025 - AI Agent Demo (FreePascal Port)

  This is a FreePascal port of the C# agent demonstration showing core concepts
  of building AI agents with LLMs.

  Conference Note - What This Demonstrates:

  1. LLM Integration
     - OpenAI-compatible API communication
     - JSON request/response handling
     - Retry logic with exponential backoff

  2. Tool System
     - Tools extend LLM capabilities
     - Manual registration (simplified vs C# reflection)
     - User approval for safety

  3. Memory Management
     - Conversation context tracking
     - Token-based limits
     - State persistence

  4. Agent Architecture
     - Orchestration of LLM + Tools + Memory
     - Multi-step reasoning (tool call loops)
     - Error handling throughout

  Usage:
    ./PascalAgent [config.json]

  If no config file is specified, it will look for 'appsettings.json' in the current directory.
}

{$mode objfpc}{$H+}{$J-}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  Classes, SysUtils,
  AgentConfiguration, LLMModels, LLMClient, ToolBase, ToolRegistry,
  FileSystemReadTool, FileSystemWriteTool, DirectoryListTool, WebTool,
  MemoryManager, Agent;

procedure RegisterBuiltInTools(ARegistry: TToolRegistry);
var
  FileReadTool: TFileSystemReadTool;
  FileWriteTool: TFileSystemWriteTool;
  DirListTool: TDirectoryListTool;
  WebTool: TWebTool;
  Meta: TToolMetadata;
begin
  WriteLn('[Main] Registering built-in tools...');

  // Register File System Read Tool
  FileReadTool := TFileSystemReadTool.Create;
  Meta := TToolMetadata.Create;
  Meta.Name := 'FileSystem.Read';
  Meta.Description := 'Read content from a file on the local file system';
  Meta.Category := 'FileSystem';
  Meta.RequiresApproval := True;
  Meta.Priority := 10;
  Meta.TimeoutSeconds := 30;
  ARegistry.RegisterTool(FileReadTool, Meta);

  // Register File System Write Tool
  FileWriteTool := TFileSystemWriteTool.Create;
  Meta := TToolMetadata.Create;
  Meta.Name := 'FileSystem.Write';
  Meta.Description := 'Write content to a file on the local file system';
  Meta.Category := 'FileSystem';
  Meta.RequiresApproval := True;
  Meta.Priority := 11;
  Meta.TimeoutSeconds := 30;
  ARegistry.RegisterTool(FileWriteTool, Meta);

  // Register Directory List Tool
  DirListTool := TDirectoryListTool.Create;
  Meta := TToolMetadata.Create;
  Meta.Name := 'Directory.List';
  Meta.Description := 'List files and directories in a specified path';
  Meta.Category := 'FileSystem';
  Meta.RequiresApproval := True;
  Meta.Priority := 12;
  Meta.TimeoutSeconds := 30;
  ARegistry.RegisterTool(DirListTool, Meta);

  // Register Web Tool
  WebTool := TWebTool.Create;
  Meta := TToolMetadata.Create;
  Meta.Name := 'web_request';
  Meta.Description := 'Make HTTP requests to URLs';
  Meta.Category := 'Web';
  Meta.RequiresApproval := True;
  Meta.Priority := 20;
  Meta.TimeoutSeconds := 30;
  ARegistry.RegisterTool(WebTool, Meta);

  WriteLn('[Main] Registered ', ARegistry.Count, ' tools');
end;

procedure ShowHelp;
begin
  WriteLn;
  WriteLn('Available Commands:');
  WriteLn('  /help   - Show this help message');
  WriteLn('  /config - Show current configuration');
  WriteLn('  /tools  - List loaded tools');
  WriteLn('  /reset  - Clear conversation history');
  WriteLn('  /save   - Save current state');
  WriteLn('  /exit   - Exit the application');
  WriteLn;
end;

procedure ShowConfig(AConfig: TAgentConfiguration);
begin
  WriteLn;
  WriteLn('Configuration:');
  WriteLn('  BaseUrl: ', AConfig.API.BaseUrl);
  WriteLn('  Reasoning Model: ', AConfig.Models.Reasoning);
  WriteLn('  Execution Model: ', AConfig.Models.Execution);
  WriteLn('  Tools Require Approval: ', AConfig.Tools.RequireApproval);
  WriteLn;
end;

procedure ShowTools(ARegistry: TToolRegistry);
var
  Tools: specialize TArray<ITool>;
  I: Integer;
  Meta: TToolMetadata;
begin
  Tools := ARegistry.GetAllTools;
  WriteLn;
  WriteLn('Loaded Tools: ', Length(Tools));
  if Length(Tools) = 0 then
  begin
    WriteLn('  (none)');
    WriteLn;
    Exit;
  end;

  for I := 0 to High(Tools) do
  begin
    Meta := ARegistry.GetToolMetadata(Tools[I].Name);
    Write('  - ', Tools[I].Name, ' [', Meta.Category, ']');
    if Meta.RequiresApproval then
      WriteLn(' (requires approval)')
    else
      WriteLn;
  end;
  WriteLn;
end;

var
  ConfigFile: string;
  Config: TAgentConfiguration;
  AgentInstance: TAgent;
  Input: string;
  Response: string;
  Success: Boolean;

begin
  WriteLn('==========================================');
  WriteLn('   EKON 2025 - AI Agent Demo (Pascal)');
  WriteLn('==========================================');
  WriteLn;

  // Determine config file
  if ParamCount > 0 then
    ConfigFile := ParamStr(1)
  else
    ConfigFile := 'appsettings.json';

  // Load configuration
  WriteLn('[Main] Loading configuration from: ', ConfigFile);
  Config := TAgentConfiguration.Create;
  try
    if FileExists(ConfigFile) then
      Config.LoadFromFile(ConfigFile)
    else
    begin
      WriteLn('[Main] Warning: Config file not found, using defaults');
      WriteLn('[Main] Please create appsettings.json with your LLM configuration');
    end;

    // Create agent
    WriteLn('[Main] Creating agent...');
    AgentInstance := TAgent.Create(Config);
    try
      // Register tools
      RegisterBuiltInTools(AgentInstance.ToolRegistry);

      // Initialize agent
      AgentInstance.Initialize;

      WriteLn;
      WriteLn('Agent initialized successfully!');
      WriteLn('Tools loaded: ', AgentInstance.ToolRegistry.Count);
      WriteLn;
      WriteLn('Type your message or use commands:');
      WriteLn('  /help   - Show available commands');
      WriteLn('  /config - Show current configuration');
      WriteLn('  /tools  - List loaded tools');
      WriteLn('  /reset  - Reset conversation');
      WriteLn('  /save   - Save current state');
      WriteLn('  /exit   - Exit the application');
      WriteLn;

      // Main loop
      while True do
      begin
        Write('> ');

        // Check for EOF (piped input finished)
        if Eof then
        begin
          WriteLn;
          WriteLn('Input stream closed.');
          Break;
        end;

        ReadLn(Input);
        Input := Trim(Input);

        if Input = '' then
          Continue;

        // Handle commands
        if (Length(Input) > 0) and (Input[1] = '/') then
        begin
          if (Input = '/help') or (Input = '/?') then
            ShowHelp
          else if Input = '/config' then
            ShowConfig(Config)
          else if Input = '/tools' then
            ShowTools(AgentInstance.ToolRegistry)
          else if Input = '/reset' then
          begin
            AgentInstance.Reset;
            WriteLn('Conversation reset.');
          end
          else if Input = '/save' then
          begin
            AgentInstance.SaveState('state/agent_state.json');
            WriteLn('State saved.');
          end
          else if (Input = '/exit') or (Input = '/quit') then
          begin
            WriteLn('Goodbye!');
            Break;
          end
          else
            WriteLn('Unknown command: ', Input);

          Continue;
        end;

        // Process message
        try
          WriteLn;
          Success := AgentInstance.ProcessMessage(Input, Response);
          WriteLn;

          if Success then
            WriteLn('Agent> ', Response)
          else
            WriteLn('Error> ', Response);

          WriteLn;
        except
          on E: Exception do
          begin
            WriteLn('Error: ', E.Message);
            WriteLn;
          end;
        end;
      end;

      // Save state on exit
      AgentInstance.SaveState('state/agent_autosave.json');

    finally
      AgentInstance.Free;
    end;
  finally
    Config.Free;
  end;

  WriteLn('Thank you for using PascalAgent!');
end.
