unit AgentConfiguration;

{$mode objfpc}{$H+}{$J-}

interface

uses
  Classes, SysUtils, fpjson, jsonparser;

type
  { TModelConfiguration - Configuration for model selection }
  TModelConfiguration = class
  private
    FReasoning: string;
    FExecution: string;
    FSummarization: string;
  public
    constructor Create;
    procedure LoadFromJSON(AObject: TJSONObject);
    function SaveToJSON: TJSONObject;

    { Model used for planning and reasoning about tasks }
    property Reasoning: string read FReasoning write FReasoning;
    { Model used for executing tasks }
    property Execution: string read FExecution write FExecution;
    { Model used for summarizing conversation history }
    property Summarization: string read FSummarization write FSummarization;
  end;

  { TApiConfiguration - API configuration for LLM endpoints }
  TApiConfiguration = class
  private
    FBaseUrl: string;
    FApiKey: string;
    FTimeout: Integer;
    FMaxRetries: Integer;
    FRetryDelayMs: Integer;
  public
    constructor Create;
    procedure LoadFromJSON(AObject: TJSONObject);
    function SaveToJSON: TJSONObject;

    { Base URL for the OpenAI-compatible API }
    property BaseUrl: string read FBaseUrl write FBaseUrl;
    { API key for authentication }
    property ApiKey: string read FApiKey write FApiKey;
    { Request timeout in seconds }
    property Timeout: Integer read FTimeout write FTimeout;
    { Maximum number of retry attempts }
    property MaxRetries: Integer read FMaxRetries write FMaxRetries;
    { Initial delay between retries in milliseconds }
    property RetryDelayMs: Integer read FRetryDelayMs write FRetryDelayMs;
  end;

  { TMemoryConfiguration - Memory management configuration }
  TMemoryConfiguration = class
  private
    FMaxTokens: Integer;
    FCompactionThreshold: Integer;
    FStateFile: string;
    FAutoSaveInterval: Integer;
  public
    constructor Create;
    procedure LoadFromJSON(AObject: TJSONObject);
    function SaveToJSON: TJSONObject;

    { Maximum tokens to keep in memory }
    property MaxTokens: Integer read FMaxTokens write FMaxTokens;
    { Threshold at which to trigger memory compaction }
    property CompactionThreshold: Integer read FCompactionThreshold write FCompactionThreshold;
    { File path for persisting agent state }
    property StateFile: string read FStateFile write FStateFile;
    { Auto-save interval in seconds }
    property AutoSaveInterval: Integer read FAutoSaveInterval write FAutoSaveInterval;
  end;

  { TToolConfiguration - Tool system configuration }
  TToolConfiguration = class
  private
    FRequireApproval: Boolean;
    FDefaultTimeout: Integer;
  public
    constructor Create;
    procedure LoadFromJSON(AObject: TJSONObject);
    function SaveToJSON: TJSONObject;

    { Whether tools require user approval before execution }
    property RequireApproval: Boolean read FRequireApproval write FRequireApproval;
    { Default timeout for tool execution in seconds }
    property DefaultTimeout: Integer read FDefaultTimeout write FDefaultTimeout;
  end;

  { TConversationConfiguration - Agent conversation behavior configuration }
  TConversationConfiguration = class
  private
    FMaxFollowUps: Integer;
    FFollowUpNudgeMessage: string;
  public
    constructor Create;
    procedure LoadFromJSON(AObject: TJSONObject);
    function SaveToJSON: TJSONObject;

    { Maximum number of follow-up cycles after tool execution }
    property MaxFollowUps: Integer read FMaxFollowUps write FMaxFollowUps;
    { System message used to nudge the model when a follow-up returns no content }
    property FollowUpNudgeMessage: string read FFollowUpNudgeMessage write FFollowUpNudgeMessage;
  end;

  { TAgentConfiguration - Root configuration class for the agent system }
  TAgentConfiguration = class
  private
    FModels: TModelConfiguration;
    FAPI: TApiConfiguration;
    FMemory: TMemoryConfiguration;
    FTools: TToolConfiguration;
    FConversation: TConversationConfiguration;
  public
    constructor Create;
    destructor Destroy; override;
    procedure LoadFromJSON(AObject: TJSONObject);
    procedure LoadFromFile(const AFileName: string);
    function SaveToJSON: TJSONObject;
    procedure SaveToFile(const AFileName: string);

    { Configuration for different model types }
    property Models: TModelConfiguration read FModels;
    { API configuration for LLM interactions }
    property API: TApiConfiguration read FAPI;
    { Memory management configuration }
    property Memory: TMemoryConfiguration read FMemory;
    { Tool system configuration }
    property Tools: TToolConfiguration read FTools;
    { Conversation/agent behavior configuration }
    property Conversation: TConversationConfiguration read FConversation;
  end;

implementation

{ TModelConfiguration }

constructor TModelConfiguration.Create;
begin
  inherited Create;
  FReasoning := '';
  FExecution := '';
  FSummarization := '';
end;

procedure TModelConfiguration.LoadFromJSON(AObject: TJSONObject);
begin
  if Assigned(AObject) then
  begin
    FReasoning := AObject.Get('Reasoning', '');
    FExecution := AObject.Get('Execution', '');
    FSummarization := AObject.Get('Summarization', '');
  end;
end;

function TModelConfiguration.SaveToJSON: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('Reasoning', FReasoning);
  Result.Add('Execution', FExecution);
  Result.Add('Summarization', FSummarization);
end;

{ TApiConfiguration }

constructor TApiConfiguration.Create;
begin
  inherited Create;
  FBaseUrl := '';
  FApiKey := '';
  FTimeout := 120;
  FMaxRetries := 5;
  FRetryDelayMs := 1000;
end;

procedure TApiConfiguration.LoadFromJSON(AObject: TJSONObject);
begin
  if Assigned(AObject) then
  begin
    FBaseUrl := AObject.Get('BaseUrl', '');
    FApiKey := AObject.Get('ApiKey', '');
    FTimeout := AObject.Get('Timeout', 120);
    FMaxRetries := AObject.Get('MaxRetries', 5);
    FRetryDelayMs := AObject.Get('RetryDelayMilliseconds', 1000);
  end;
end;

function TApiConfiguration.SaveToJSON: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('BaseUrl', FBaseUrl);
  Result.Add('ApiKey', FApiKey);
  Result.Add('Timeout', FTimeout);
  Result.Add('MaxRetries', FMaxRetries);
  Result.Add('RetryDelayMilliseconds', FRetryDelayMs);
end;

{ TMemoryConfiguration }

constructor TMemoryConfiguration.Create;
begin
  inherited Create;
  FMaxTokens := 8000;
  FCompactionThreshold := 6000;
  FStateFile := 'agent_state.json';
  FAutoSaveInterval := 30;
end;

procedure TMemoryConfiguration.LoadFromJSON(AObject: TJSONObject);
begin
  if Assigned(AObject) then
  begin
    FMaxTokens := AObject.Get('MaxTokens', 8000);
    FCompactionThreshold := AObject.Get('CompactionThreshold', 6000);
    FStateFile := AObject.Get('StateFile', 'agent_state.json');
    FAutoSaveInterval := AObject.Get('AutoSaveInterval', 30);
  end;
end;

function TMemoryConfiguration.SaveToJSON: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('MaxTokens', FMaxTokens);
  Result.Add('CompactionThreshold', FCompactionThreshold);
  Result.Add('StateFile', FStateFile);
  Result.Add('AutoSaveInterval', FAutoSaveInterval);
end;

{ TToolConfiguration }

constructor TToolConfiguration.Create;
begin
  inherited Create;
  FRequireApproval := True;
  FDefaultTimeout := 30;
end;

procedure TToolConfiguration.LoadFromJSON(AObject: TJSONObject);
begin
  if Assigned(AObject) then
  begin
    FRequireApproval := AObject.Get('RequireApproval', True);
    FDefaultTimeout := AObject.Get('DefaultTimeout', 30);
  end;
end;

function TToolConfiguration.SaveToJSON: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('RequireApproval', FRequireApproval);
  Result.Add('DefaultTimeout', FDefaultTimeout);
end;

{ TConversationConfiguration }

constructor TConversationConfiguration.Create;
begin
  inherited Create;
  FMaxFollowUps := 3;
  FFollowUpNudgeMessage := 'Continue and complete the remaining requested changes.';
end;

procedure TConversationConfiguration.LoadFromJSON(AObject: TJSONObject);
begin
  if Assigned(AObject) then
  begin
    FMaxFollowUps := AObject.Get('MaxFollowUps', 3);
    FFollowUpNudgeMessage := AObject.Get('FollowUpNudgeSystemMessage',
      'Continue and complete the remaining requested changes.');
  end;
end;

function TConversationConfiguration.SaveToJSON: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('MaxFollowUps', FMaxFollowUps);
  Result.Add('FollowUpNudgeSystemMessage', FFollowUpNudgeMessage);
end;

{ TAgentConfiguration }

constructor TAgentConfiguration.Create;
begin
  inherited Create;
  FModels := TModelConfiguration.Create;
  FAPI := TApiConfiguration.Create;
  FMemory := TMemoryConfiguration.Create;
  FTools := TToolConfiguration.Create;
  FConversation := TConversationConfiguration.Create;
end;

destructor TAgentConfiguration.Destroy;
begin
  FModels.Free;
  FAPI.Free;
  FMemory.Free;
  FTools.Free;
  FConversation.Free;
  inherited Destroy;
end;

procedure TAgentConfiguration.LoadFromJSON(AObject: TJSONObject);
var
  SubObj: TJSONObject;
begin
  if not Assigned(AObject) then Exit;

  SubObj := AObject.Get('Agent', TJSONObject(nil));
  if Assigned(SubObj) then
  begin
    FModels.LoadFromJSON(SubObj.Get('Models', TJSONObject(nil)));
    FAPI.LoadFromJSON(SubObj.Get('API', TJSONObject(nil)));
    FMemory.LoadFromJSON(SubObj.Get('Memory', TJSONObject(nil)));
    FTools.LoadFromJSON(SubObj.Get('Tools', TJSONObject(nil)));
    FConversation.LoadFromJSON(SubObj.Get('Conversation', TJSONObject(nil)));
  end;
end;

procedure TAgentConfiguration.LoadFromFile(const AFileName: string);
var
  JsonStr: string;
  JsonData: TJSONData;
  F: TextFile;
  Line: string;
begin
  JsonStr := '';
  AssignFile(F, AFileName);
  try
    Reset(F);
    while not EOF(F) do
    begin
      ReadLn(F, Line);
      JsonStr := JsonStr + Line;
    end;
    CloseFile(F);

    JsonData := GetJSON(JsonStr);
    try
      if JsonData is TJSONObject then
        LoadFromJSON(TJSONObject(JsonData));
    finally
      JsonData.Free;
    end;
  except
    on E: Exception do
      WriteLn('Error loading configuration: ', E.Message);
  end;
end;

function TAgentConfiguration.SaveToJSON: TJSONObject;
var
  AgentObj: TJSONObject;
begin
  Result := TJSONObject.Create;
  AgentObj := TJSONObject.Create;

  AgentObj.Add('Models', FModels.SaveToJSON);
  AgentObj.Add('API', FAPI.SaveToJSON);
  AgentObj.Add('Memory', FMemory.SaveToJSON);
  AgentObj.Add('Tools', FTools.SaveToJSON);
  AgentObj.Add('Conversation', FConversation.SaveToJSON);

  Result.Add('Agent', AgentObj);
end;

procedure TAgentConfiguration.SaveToFile(const AFileName: string);
var
  JsonObj: TJSONObject;
  JsonStr: string;
  F: TextFile;
begin
  JsonObj := SaveToJSON;
  try
    JsonStr := JsonObj.FormatJSON;
    AssignFile(F, AFileName);
    try
      Rewrite(F);
      Write(F, JsonStr);
      CloseFile(F);
    except
      on E: Exception do
        WriteLn('Error saving configuration: ', E.Message);
    end;
  finally
    JsonObj.Free;
  end;
end;

end.
