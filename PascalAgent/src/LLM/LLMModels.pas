unit LLMModels;

{$mode objfpc}{$H+}{$J-}

interface

uses
  Classes, SysUtils, fpjson, fgl;

type
  { Forward declarations }
  TToolCall = class;
  TToolCallList = specialize TFPGObjectList<TToolCall>;

  { TMessage - Represents a message in a conversation }
  TMessage = class
  private
    FRole: string;
    FContent: string;
    FName: string;
    FToolCalls: TToolCallList;
    FToolCallId: string;
    FTimestamp: TDateTime;
    FTokenCount: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    procedure LoadFromJSON(AObject: TJSONObject);
    function SaveToJSON: TJSONObject;
    procedure EstimateTokens;
    function Clone: TMessage;

    { Static factory methods }
    class function System(const AContent: string): TMessage;
    class function User(const AContent: string): TMessage;
    class function Assistant(const AContent: string): TMessage;
    class function Tool(const AContent, AToolCallId: string): TMessage;

    { Role of the message sender (system, user, assistant, tool) }
    property Role: string read FRole write FRole;
    { Content of the message }
    property Content: string read FContent write FContent;
    { Name of the sender (optional, used for tool messages) }
    property Name: string read FName write FName;
    { Tool calls made by the assistant (optional) }
    property ToolCalls: TToolCallList read FToolCalls;
    { ID of the tool call this message is responding to (for tool role) }
    property ToolCallId: string read FToolCallId write FToolCallId;
    { Timestamp when the message was created }
    property Timestamp: TDateTime read FTimestamp write FTimestamp;
    { Estimated token count for this message }
    property TokenCount: Integer read FTokenCount write FTokenCount;
  end;

  TMessageList = specialize TFPGObjectList<TMessage>;

  { TFunctionCall - Represents a function call in a tool call }
  TFunctionCall = class
  private
    FName: string;
    FArguments: string;
  public
    procedure LoadFromJSON(AObject: TJSONObject);
    function SaveToJSON: TJSONObject;

    { Name of the function to call }
    property Name: string read FName write FName;
    { JSON string containing the function arguments }
    property Arguments: string read FArguments write FArguments;
  end;

  { TToolCall - Represents a tool call requested by the LLM }
  TToolCall = class
  private
    FId: string;
    FType: string;
    FIndex: Integer;
    FFunction: TFunctionCall;
  public
    constructor Create;
    destructor Destroy; override;
    procedure LoadFromJSON(AObject: TJSONObject);
    function SaveToJSON: TJSONObject;

    { Unique identifier for this tool call }
    property Id: string read FId write FId;
    { Type of tool call (usually "function") }
    property ToolType: string read FType write FType;
    { Index of this tool call in a batch }
    property Index: Integer read FIndex write FIndex;
    { Function to be called }
    property Func: TFunctionCall read FFunction;
  end;

  { TUsage - Token usage information }
  TUsage = class
  private
    FPromptTokens: Integer;
    FCompletionTokens: Integer;
    FTotalTokens: Integer;
    FCacheReadInputTokens: Integer;
    FCacheCreationInputTokens: Integer;
  public
    procedure LoadFromJSON(AObject: TJSONObject);
    function SaveToJSON: TJSONObject;

    property PromptTokens: Integer read FPromptTokens write FPromptTokens;
    property CompletionTokens: Integer read FCompletionTokens write FCompletionTokens;
    property TotalTokens: Integer read FTotalTokens write FTotalTokens;
    property CacheReadInputTokens: Integer read FCacheReadInputTokens write FCacheReadInputTokens;
    property CacheCreationInputTokens: Integer read FCacheCreationInputTokens write FCacheCreationInputTokens;
  end;

  { TChoice - Represents a choice in a chat response }
  TChoice = class
  private
    FIndex: Integer;
    FMessage: TMessage;
    FFinishReason: string;
  public
    constructor Create;
    destructor Destroy; override;
    procedure LoadFromJSON(AObject: TJSONObject);
    function SaveToJSON: TJSONObject;

    property Index: Integer read FIndex write FIndex;
    property Message: TMessage read FMessage;
    property FinishReason: string read FFinishReason write FFinishReason;
  end;

  TChoiceList = specialize TFPGObjectList<TChoice>;

  { TChatResponse - Response from chat completions API }
  TChatResponse = class
  private
    FId: string;
    FObject: string;
    FCreated: Int64;
    FModel: string;
    FChoices: TChoiceList;
    FUsage: TUsage;
  public
    constructor Create;
    destructor Destroy; override;
    procedure LoadFromJSON(AObject: TJSONObject);
    function SaveToJSON: TJSONObject;
    function GetMessage: TMessage;

    property Id: string read FId write FId;
    property ObjType: string read FObject write FObject;
    property Created: Int64 read FCreated write FCreated;
    property Model: string read FModel write FModel;
    property Choices: TChoiceList read FChoices;
    property Usage: TUsage read FUsage;
  end;

  { TToolDefinition - OpenAI-compatible tool definition }
  TToolDefinition = class
  private
    FType: string;
    FName: string;
    FDescription: string;
    FParametersSchema: string;
    FRequiresConfirmation: Boolean;
  public
    constructor Create;
    function SaveToJSON: TJSONObject;

    property ToolType: string read FType write FType;
    property Name: string read FName write FName;
    property Description: string read FDescription write FDescription;
    property ParametersSchema: string read FParametersSchema write FParametersSchema;
    property RequiresConfirmation: Boolean read FRequiresConfirmation write FRequiresConfirmation;
  end;

  TToolDefinitionList = specialize TFPGObjectList<TToolDefinition>;

  { TChatRequest - Request for chat completions API }
  TChatRequest = class
  private
    FModel: string;
    FMessages: TMessageList;
    FTools: TToolDefinitionList;
    FTemperature: Double;
    FMaxTokens: Integer;
    FStream: Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    function SaveToJSON: TJSONObject;

    property Model: string read FModel write FModel;
    property Messages: TMessageList read FMessages;
    property Tools: TToolDefinitionList read FTools;
    property Temperature: Double read FTemperature write FTemperature;
    property MaxTokens: Integer read FMaxTokens write FMaxTokens;
    property Stream: Boolean read FStream write FStream;
  end;

implementation

{ TMessage }

constructor TMessage.Create;
begin
  inherited Create;
  FRole := '';
  FContent := '';
  FName := '';
  FToolCalls := TToolCallList.Create(True);
  FToolCallId := '';
  FTimestamp := Now;
  FTokenCount := 0;
end;

destructor TMessage.Destroy;
begin
  FToolCalls.Free;
  inherited Destroy;
end;

procedure TMessage.LoadFromJSON(AObject: TJSONObject);
var
  ToolCallsArray: TJSONArray;
  I: Integer;
  TC: TToolCall;
begin
  if not Assigned(AObject) then Exit;

  FRole := AObject.Get('role', '');
  FContent := AObject.Get('content', '');
  FName := AObject.Get('name', '');
  FToolCallId := AObject.Get('tool_call_id', '');

  // Load tool calls if present
  ToolCallsArray := AObject.Get('tool_calls', TJSONArray(nil));
  if Assigned(ToolCallsArray) then
  begin
    FToolCalls.Clear;
    for I := 0 to ToolCallsArray.Count - 1 do
    begin
      if ToolCallsArray.Items[I] is TJSONObject then
      begin
        TC := TToolCall.Create;
        TC.LoadFromJSON(TJSONObject(ToolCallsArray.Items[I]));
        FToolCalls.Add(TC);
      end;
    end;
  end;
end;

function TMessage.SaveToJSON: TJSONObject;
var
  ToolCallsArray: TJSONArray;
  I: Integer;
begin
  Result := TJSONObject.Create;
  Result.Add('role', FRole);

  if FContent <> '' then
    Result.Add('content', FContent);

  if FName <> '' then
    Result.Add('name', FName);

  if FToolCallId <> '' then
    Result.Add('tool_call_id', FToolCallId);

  if FToolCalls.Count > 0 then
  begin
    ToolCallsArray := TJSONArray.Create;
    for I := 0 to FToolCalls.Count - 1 do
      ToolCallsArray.Add(FToolCalls[I].SaveToJSON);
    Result.Add('tool_calls', ToolCallsArray);
  end;
end;

procedure TMessage.EstimateTokens;
var
  Count: Integer;
  I: Integer;
begin
  Count := 0;

  // Count content tokens (rough estimate: 1 token ≈ 4 characters)
  if FContent <> '' then
    Count := Count + (Length(FContent) div 4);

  // Count tool call tokens
  for I := 0 to FToolCalls.Count - 1 do
  begin
    if FToolCalls[I].Func.Arguments <> '' then
      Count := Count + (Length(FToolCalls[I].Func.Arguments) div 4);
    Count := Count + 10; // Overhead for structure
  end;

  // Add overhead for role and structure
  Count := Count + 5;

  FTokenCount := Count;
end;

function TMessage.Clone: TMessage;
var
  I: Integer;
  TC: TToolCall;
begin
  Result := TMessage.Create;
  Result.Role := FRole;
  Result.Content := FContent;
  Result.Name := FName;
  Result.ToolCallId := FToolCallId;
  Result.Timestamp := FTimestamp;
  Result.TokenCount := FTokenCount;

  for I := 0 to FToolCalls.Count - 1 do
  begin
    TC := TToolCall.Create;
    TC.Id := FToolCalls[I].Id;
    TC.ToolType := FToolCalls[I].ToolType;
    TC.Index := FToolCalls[I].Index;
    TC.Func.Name := FToolCalls[I].Func.Name;
    TC.Func.Arguments := FToolCalls[I].Func.Arguments;
    Result.ToolCalls.Add(TC);
  end;
end;

class function TMessage.System(const AContent: string): TMessage;
begin
  Result := TMessage.Create;
  Result.Role := 'system';
  Result.Content := AContent;
end;

class function TMessage.User(const AContent: string): TMessage;
begin
  Result := TMessage.Create;
  Result.Role := 'user';
  Result.Content := AContent;
end;

class function TMessage.Assistant(const AContent: string): TMessage;
begin
  Result := TMessage.Create;
  Result.Role := 'assistant';
  Result.Content := AContent;
end;

class function TMessage.Tool(const AContent, AToolCallId: string): TMessage;
begin
  Result := TMessage.Create;
  Result.Role := 'tool';
  Result.Content := AContent;
  Result.ToolCallId := AToolCallId;
end;

{ TFunctionCall }

procedure TFunctionCall.LoadFromJSON(AObject: TJSONObject);
begin
  if not Assigned(AObject) then Exit;
  FName := AObject.Get('name', '');
  FArguments := AObject.Get('arguments', '');
end;

function TFunctionCall.SaveToJSON: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('name', FName);
  Result.Add('arguments', FArguments);
end;

{ TToolCall }

constructor TToolCall.Create;
begin
  inherited Create;
  FId := '';
  FType := 'function';
  FIndex := 0;
  FFunction := TFunctionCall.Create;
end;

destructor TToolCall.Destroy;
begin
  FFunction.Free;
  inherited Destroy;
end;

procedure TToolCall.LoadFromJSON(AObject: TJSONObject);
var
  FuncObj: TJSONObject;
begin
  if not Assigned(AObject) then Exit;

  FId := AObject.Get('id', '');
  FType := AObject.Get('type', 'function');
  FIndex := AObject.Get('index', 0);

  FuncObj := AObject.Get('function', TJSONObject(nil));
  if Assigned(FuncObj) then
    FFunction.LoadFromJSON(FuncObj);
end;

function TToolCall.SaveToJSON: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('id', FId);
  Result.Add('type', FType);
  Result.Add('index', FIndex);
  Result.Add('function', FFunction.SaveToJSON);
end;

{ TUsage }

procedure TUsage.LoadFromJSON(AObject: TJSONObject);
begin
  if not Assigned(AObject) then Exit;

  FPromptTokens := AObject.Get('prompt_tokens', 0);
  FCompletionTokens := AObject.Get('completion_tokens', 0);
  FTotalTokens := AObject.Get('total_tokens', 0);
  FCacheReadInputTokens := AObject.Get('cache_read_input_tokens', 0);
  FCacheCreationInputTokens := AObject.Get('cache_creation_input_tokens', 0);
end;

function TUsage.SaveToJSON: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('prompt_tokens', FPromptTokens);
  Result.Add('completion_tokens', FCompletionTokens);
  Result.Add('total_tokens', FTotalTokens);
  if FCacheReadInputTokens > 0 then
    Result.Add('cache_read_input_tokens', FCacheReadInputTokens);
  if FCacheCreationInputTokens > 0 then
    Result.Add('cache_creation_input_tokens', FCacheCreationInputTokens);
end;

{ TChoice }

constructor TChoice.Create;
begin
  inherited Create;
  FIndex := 0;
  FMessage := TMessage.Create;
  FFinishReason := '';
end;

destructor TChoice.Destroy;
begin
  FMessage.Free;
  inherited Destroy;
end;

procedure TChoice.LoadFromJSON(AObject: TJSONObject);
var
  MsgObj: TJSONObject;
begin
  if not Assigned(AObject) then Exit;

  FIndex := AObject.Get('index', 0);
  FFinishReason := AObject.Get('finish_reason', '');

  MsgObj := AObject.Get('message', TJSONObject(nil));
  if Assigned(MsgObj) then
    FMessage.LoadFromJSON(MsgObj);
end;

function TChoice.SaveToJSON: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('index', FIndex);
  Result.Add('message', FMessage.SaveToJSON);
  Result.Add('finish_reason', FFinishReason);
end;

{ TChatResponse }

constructor TChatResponse.Create;
begin
  inherited Create;
  FId := '';
  FObject := '';
  FCreated := 0;
  FModel := '';
  FChoices := TChoiceList.Create(True);
  FUsage := TUsage.Create;
end;

destructor TChatResponse.Destroy;
begin
  FChoices.Free;
  FUsage.Free;
  inherited Destroy;
end;

procedure TChatResponse.LoadFromJSON(AObject: TJSONObject);
var
  ChoicesArray: TJSONArray;
  UsageObj: TJSONObject;
  I: Integer;
  Choice: TChoice;
begin
  if not Assigned(AObject) then Exit;

  FId := AObject.Get('id', '');
  FObject := AObject.Get('object', '');
  FCreated := AObject.Get('created', Int64(0));
  FModel := AObject.Get('model', '');

  // Load choices
  ChoicesArray := AObject.Get('choices', TJSONArray(nil));
  if Assigned(ChoicesArray) then
  begin
    FChoices.Clear;
    for I := 0 to ChoicesArray.Count - 1 do
    begin
      if ChoicesArray.Items[I] is TJSONObject then
      begin
        Choice := TChoice.Create;
        Choice.LoadFromJSON(TJSONObject(ChoicesArray.Items[I]));
        FChoices.Add(Choice);
      end;
    end;
  end;

  // Load usage
  UsageObj := AObject.Get('usage', TJSONObject(nil));
  if Assigned(UsageObj) then
    FUsage.LoadFromJSON(UsageObj);
end;

function TChatResponse.SaveToJSON: TJSONObject;
var
  ChoicesArray: TJSONArray;
  I: Integer;
begin
  Result := TJSONObject.Create;
  Result.Add('id', FId);
  Result.Add('object', FObject);
  Result.Add('created', FCreated);
  Result.Add('model', FModel);

  ChoicesArray := TJSONArray.Create;
  for I := 0 to FChoices.Count - 1 do
    ChoicesArray.Add(FChoices[I].SaveToJSON);
  Result.Add('choices', ChoicesArray);

  Result.Add('usage', FUsage.SaveToJSON);
end;

function TChatResponse.GetMessage: TMessage;
begin
  if FChoices.Count > 0 then
    Result := FChoices[0].Message
  else
    Result := nil;
end;

{ TToolDefinition }

constructor TToolDefinition.Create;
begin
  inherited Create;
  FType := 'function';
  FName := '';
  FDescription := '';
  FParametersSchema := '{}';
  FRequiresConfirmation := False;
end;

function TToolDefinition.SaveToJSON: TJSONObject;
var
  FuncObj: TJSONObject;
  ParamsData: TJSONData;
begin
  Result := TJSONObject.Create;
  Result.Add('type', FType);

  FuncObj := TJSONObject.Create;
  FuncObj.Add('name', FName);
  FuncObj.Add('description', FDescription);

  try
    ParamsData := GetJSON(FParametersSchema);
    FuncObj.Add('parameters', ParamsData);
  except
    // If schema is invalid, use empty object
    FuncObj.Add('parameters', TJSONObject.Create);
  end;

  Result.Add('function', FuncObj);
end;

{ TChatRequest }

constructor TChatRequest.Create;
begin
  inherited Create;
  FModel := '';
  FMessages := TMessageList.Create(True);
  FTools := TToolDefinitionList.Create(True);
  FTemperature := 0.7;
  FMaxTokens := 4000;
  FStream := False;
end;

destructor TChatRequest.Destroy;
begin
  FMessages.Free;
  FTools.Free;
  inherited Destroy;
end;

function TChatRequest.SaveToJSON: TJSONObject;
var
  MessagesArray: TJSONArray;
  ToolsArray: TJSONArray;
  I: Integer;
begin
  Result := TJSONObject.Create;
  Result.Add('model', FModel);

  // Add messages
  MessagesArray := TJSONArray.Create;
  for I := 0 to FMessages.Count - 1 do
    MessagesArray.Add(FMessages[I].SaveToJSON);
  Result.Add('messages', MessagesArray);

  // Add tools if any
  if FTools.Count > 0 then
  begin
    ToolsArray := TJSONArray.Create;
    for I := 0 to FTools.Count - 1 do
      ToolsArray.Add(FTools[I].SaveToJSON);
    Result.Add('tools', ToolsArray);
  end;

  Result.Add('temperature', FTemperature);
  Result.Add('max_tokens', FMaxTokens);

  if FStream then
    Result.Add('stream', True);
end;

end.
