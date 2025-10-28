unit Agent;

{
  Conference Note - Main Agent Implementation:

  This is the heart of our AI agent system, demonstrating key patterns for EKON 2025:
  - Orchestration between LLM, tools, and memory management
  - Multi-step reasoning with tool execution
  - State management and error handling
  - Integration of all components into a cohesive system

  Simplified compared to the C# version but demonstrates the same core concepts.
}

{$mode objfpc}{$H+}{$J-}

interface

uses
  Classes, SysUtils, fpjson, LLMModels, LLMClient, ToolBase, ToolRegistry,
  MemoryManager, AgentConfiguration, ToolApprovalManager;

type
  { TAgent - Main agent implementation }
  TAgent = class
  private
    FConfig: TAgentConfiguration;
    FLLMClient: TLLMClient;
    FToolRegistry: TToolRegistry;
    FMemoryManager: TMemoryManager;
    FApprovalManager: TToolApprovalManager;
    FSystemPrompt: string;
    FMessageCount: Integer;
    FToolCallCount: Integer;

    function BuildSystemPrompt: string;
    function ExecuteToolsAsync(AToolCalls: TToolCallList; ARequest: TChatRequest): Boolean;
  public
    constructor Create(AConfig: TAgentConfiguration);
    destructor Destroy; override;

    { Initialize the agent (load tools, etc.) }
    procedure Initialize;

    { Process a user message and generate a response }
    function ProcessMessage(const AUserMessage: string; out AResponse: string): Boolean;

    { Reset the agent state }
    procedure Reset;

    { Save and load state }
    procedure SaveState(const AFileName: string);
    procedure LoadState(const AFileName: string);

    property Config: TAgentConfiguration read FConfig;
    property ToolRegistry: TToolRegistry read FToolRegistry;
    property MemoryManager: TMemoryManager read FMemoryManager;
    property MessageCount: Integer read FMessageCount;
    property ToolCallCount: Integer read FToolCallCount;
  end;

implementation

{ TAgent }

constructor TAgent.Create(AConfig: TAgentConfiguration);
begin
  inherited Create;
  FConfig := AConfig;
  FLLMClient := TLLMClient.Create(AConfig);
  FToolRegistry := TToolRegistry.Create;
  FMemoryManager := TMemoryManager.Create(
    AConfig.Memory.MaxTokens,
    AConfig.Memory.CompactionThreshold
  );
  FApprovalManager := TToolApprovalManager.Create(AConfig.Tools.RequireApproval);
  FSystemPrompt := 'You are a helpful AI assistant.';
  FMessageCount := 0;
  FToolCallCount := 0;
end;

destructor TAgent.Destroy;
begin
  FLLMClient.Free;
  FToolRegistry.Free;
  FMemoryManager.Free;
  FApprovalManager.Free;
  inherited Destroy;
end;

procedure TAgent.Initialize;
var
  PromptFile: string;
  F: TextFile;
  Line: string;
begin
  WriteLn('[Agent] Initializing...');

  // Conference Note: In the C# version, tools are discovered via reflection.
  // Here we manually register tools since Pascal's RTTI is more limited.
  // See RegisterBuiltInTools in the main program for tool registration.

  // Load system prompt from file (matches C# EkonAgent)
  PromptFile := 'Prompts/system.md';
  if FileExists(PromptFile) then
  begin
    FSystemPrompt := '';
    AssignFile(F, PromptFile);
    System.Reset(F);
    try
      while not EOF(F) do
      begin
        ReadLn(F, Line);
        if FSystemPrompt <> '' then
          FSystemPrompt := FSystemPrompt + LineEnding;
        FSystemPrompt := FSystemPrompt + Line;
      end;
      WriteLn('[Agent] Loaded system prompt from ', PromptFile, ' (', Length(FSystemPrompt), ' chars)');
    finally
      CloseFile(F);
    end;
  end
  else
  begin
    WriteLn('[Agent] Warning: System prompt file not found: ', PromptFile);
    FSystemPrompt := 'You are a helpful AI assistant.';
  end;

  WriteLn('[Agent] Initialization complete');
  WriteLn('[Agent] Registered tools: ', FToolRegistry.Count);
end;

function TAgent.BuildSystemPrompt: string;
var
  Tools: specialize TArray<ITool>;
  I: Integer;
begin
  Result := FSystemPrompt;

  Tools := FToolRegistry.GetAllTools;
  if Length(Tools) > 0 then
  begin
    Result := Result + LineEnding + LineEnding + 'You have access to the following tools:' + LineEnding;
    for I := 0 to High(Tools) do
      Result := Result + '- ' + Tools[I].Name + ': ' + Tools[I].Description + LineEnding;
    Result := Result + LineEnding + 'Use tools when appropriate to help answer questions.';
  end;
end;

function TAgent.ExecuteToolsAsync(AToolCalls: TToolCallList; ARequest: TChatRequest): Boolean;
var
  I: Integer;
  TC: TToolCall;
  Tool: ITool;
  Meta: TToolMetadata;
  ToolResult: TToolResult;
  ResultMsg: TMessage;
  ApprovalResult: TToolApprovalResult;
begin
  Result := True;

  WriteLn('[Agent] Executing ', AToolCalls.Count, ' tool(s)...');

  for I := 0 to AToolCalls.Count - 1 do
  begin
    TC := AToolCalls[I];

    if not Assigned(TC.Func) then
      Continue;

    Tool := FToolRegistry.GetTool(TC.Func.Name);
    if not Assigned(Tool) then
    begin
      WriteLn('[Agent] Tool not found: ', TC.Func.Name);
      ResultMsg := TMessage.Tool('Tool not found: ' + TC.Func.Name, TC.Id);
      ARequest.Messages.Add(ResultMsg);
      Continue;
    end;

    Meta := FToolRegistry.GetToolMetadata(TC.Func.Name);

    // Request approval using the new approval manager
    ApprovalResult := FApprovalManager.RequestApproval(Tool.Name, Tool.Description, TC.Func.Arguments);

    if not ApprovalResult.Approved then
    begin
      WriteLn('[Agent] Tool execution denied: ', Tool.Name);
      if ApprovalResult.Reason <> '' then
        ResultMsg := TMessage.Tool('Tool execution denied: ' + ApprovalResult.Reason, TC.Id)
      else
        ResultMsg := TMessage.Tool('Tool execution denied by user', TC.Id);
      ARequest.Messages.Add(ResultMsg);
      Continue;
    end;

    // Execute tool
    try
      WriteLn('[Agent] Executing tool: ', Tool.Name);
      ToolResult := Tool.Execute(TC.Func.Arguments);

      if ToolResult.Success then
        WriteLn('[Agent] Tool succeeded: ', Copy(ToolResult.Content, 1, 100))
      else
        WriteLn('[Agent] Tool failed: ', ToolResult.Content);

      // Add result to messages
      ResultMsg := TMessage.Tool(ToolResult.Content, TC.Id);
      ARequest.Messages.Add(ResultMsg);

      Inc(FToolCallCount);
    except
      on E: Exception do
      begin
        WriteLn('[Agent] Tool execution error: ', E.Message);
        ResultMsg := TMessage.Tool('Error: ' + E.Message, TC.Id);
        ARequest.Messages.Add(ResultMsg);
      end;
    end;
  end;
end;

function TAgent.ProcessMessage(const AUserMessage: string; out AResponse: string): Boolean;
var
  Request: TChatRequest;
  Response: TChatResponse;
  SystemMsg, UserMsg: TMessage;
  MemEntry: TMemoryEntry;
  Context: string;
  ToolDefs: TToolDefinitionList;
  AssistantMsg: TMessage;
  FollowUps: Integer;
  I: Integer;
begin
  Result := False;
  AResponse := '';

  WriteLn('[Agent] Processing message: ', Copy(AUserMessage, 1, 50), '...');

  try
    // Add user message to memory
    MemEntry := TMemoryEntry.Create;
    MemEntry.MemoryType := mtUser;
    MemEntry.Content := AUserMessage;
    FMemoryManager.AddMemory(MemEntry);

    Inc(FMessageCount);

    // Build context
    Context := FMemoryManager.BuildContext(4000);

    // Create request
    Request := TChatRequest.Create;
    try
      Request.Model := FConfig.Models.Reasoning;
      Request.Temperature := 0.7;
      Request.MaxTokens := 4000;

      // Add system prompt
      SystemMsg := TMessage.System(BuildSystemPrompt);
      Request.Messages.Add(SystemMsg);

      // Add context if available
      if Context <> '' then
      begin
        SystemMsg := TMessage.System('Previous conversation context:' + LineEnding + Context);
        Request.Messages.Add(SystemMsg);
      end;

      // Add user message
      UserMsg := TMessage.User(AUserMessage);
      Request.Messages.Add(UserMsg);

      // Add tools
      ToolDefs := FToolRegistry.GenerateToolDefinitions;
      try
        if ToolDefs.Count > 0 then
        begin
          for I := 0 to ToolDefs.Count - 1 do
            Request.Tools.Add(ToolDefs[I]);
        end;

        // Send initial request
        WriteLn('[Agent] Sending request to LLM...');
        if not FLLMClient.Complete(Request, Response) then
        begin
          AResponse := 'Error: Failed to communicate with LLM';
          Exit(False);
        end;

        // Process response
        AssistantMsg := Response.GetMessage;
        if not Assigned(AssistantMsg) then
        begin
          AResponse := 'Error: No response from LLM';
          Exit(False);
        end;

        // Conference Note: Handle tool calls in a loop (follow-up pattern)
        // The LLM may need multiple rounds of tool calls to complete a task
        FollowUps := 0;
        while Assigned(AssistantMsg) and (AssistantMsg.ToolCalls.Count > 0) and
              (FollowUps < FConfig.Conversation.MaxFollowUps) do
        begin
          WriteLn('[Agent] LLM requested ', AssistantMsg.ToolCalls.Count, ' tool calls');

          // Add assistant message with tool calls
          Request.Messages.Add(AssistantMsg.Clone);

          // Execute tools
          ExecuteToolsAsync(AssistantMsg.ToolCalls, Request);

          // Request completion again
          Request.Model := FConfig.Models.Execution;
          if not FLLMClient.Complete(Request, Response) then
          begin
            AResponse := 'Error: Failed to get tool execution response';
            Exit(False);
          end;

          AssistantMsg := Response.GetMessage;
          Inc(FollowUps);
        end;

        // Get final response
        if Assigned(AssistantMsg) and (AssistantMsg.Content <> '') then
        begin
          AResponse := AssistantMsg.Content;

          // Add to memory
          MemEntry := TMemoryEntry.Create;
          MemEntry.MemoryType := mtAssistant;
          MemEntry.Content := AResponse;
          FMemoryManager.AddMemory(MemEntry);

          Result := True;
        end
        else
          AResponse := 'No response from model';

      finally
        // Note: ToolDefs objects are now owned by Request.Tools, don't free them separately
      end;
    finally
      Request.Free;
    end;
  except
    on E: Exception do
    begin
      WriteLn('[Agent] Error processing message: ', E.Message);
      AResponse := 'Error: ' + E.Message;
      Result := False;
    end;
  end;
end;

procedure TAgent.Reset;
begin
  FMemoryManager.Clear;
  FMessageCount := 0;
  FToolCallCount := 0;
  WriteLn('[Agent] Reset complete');
end;

procedure TAgent.SaveState(const AFileName: string);
begin
  FMemoryManager.SaveToFile(AFileName);
  WriteLn('[Agent] State saved to ', AFileName);
end;

procedure TAgent.LoadState(const AFileName: string);
begin
  FMemoryManager.LoadFromFile(AFileName);
  WriteLn('[Agent] State loaded from ', AFileName);
end;

end.
