unit ToolBase;

{
  Conference Note - Tool System:

  This unit defines the base interface and types for the agent's tool system.
  Tools extend the LLM's capabilities beyond text generation by allowing it to:
  - Read and write files
  - Make web requests
  - Execute system commands
  - Access databases, APIs, etc.

  In the C# version, tools are discovered via reflection. In this Pascal version,
  tools are manually registered for simplicity (FreePascal's RTTI is more limited).
}

{$mode objfpc}{$H+}{$J-}

interface

uses
  Classes, SysUtils, fpjson, fgl;

type
  { Forward declarations }
  TToolResult = class;

  { ITool - Base interface for all agent tools }
  ITool = interface
    ['{E8F7D6C5-B4A3-9281-7160-5049D3C2E1F0}']

    { Name of the tool (used for identification) }
    function GetName: string;

    { Description of what the tool does }
    function GetDescription: string;

    { JSON schema describing the tool's parameters }
    function GetParametersSchema: string;

    { Execute the tool with the given parameters }
    function Execute(const AParameters: string): TToolResult;

    property Name: string read GetName;
    property Description: string read GetDescription;
    property ParametersSchema: string read GetParametersSchema;
  end;

  { TToolResult - Result from tool execution }
  TToolResult = class
  private
    FSuccess: Boolean;
    FContent: string;
    FMetadata: TJSONObject;
  public
    constructor Create;
    destructor Destroy; override;

    { Create a successful result }
    class function Ok(const AContent: string): TToolResult; overload;
    class function Ok(const AContent: string; AMetadata: TJSONObject): TToolResult; overload;

    { Create a failure result }
    class function Error(const AError: string): TToolResult;

    { Whether the tool execution was successful }
    property Success: Boolean read FSuccess write FSuccess;
    { The result content (on success) or error message (on failure) }
    property Content: string read FContent write FContent;
    { Optional metadata about the execution }
    property Metadata: TJSONObject read FMetadata write FMetadata;
  end;

  { TToolMetadata - Metadata about a registered tool }
  TToolMetadata = class
  private
    FName: string;
    FDescription: string;
    FCategory: string;
    FRequiresApproval: Boolean;
    FPriority: Integer;
    FTimeoutSeconds: Integer;
  public
    constructor Create;

    property Name: string read FName write FName;
    property Description: string read FDescription write FDescription;
    property Category: string read FCategory write FCategory;
    property RequiresApproval: Boolean read FRequiresApproval write FRequiresApproval;
    property Priority: Integer read FPriority write FPriority;
    property TimeoutSeconds: Integer read FTimeoutSeconds write FTimeoutSeconds;
  end;

  { TToolApprovalResult - Result of requesting user approval for a tool }
  TToolApprovalResult = record
    Approved: Boolean;
    Reason: string;
    ApplyToSession: Boolean;
  end;

implementation

{ TToolResult }

constructor TToolResult.Create;
begin
  inherited Create;
  FSuccess := False;
  FContent := '';
  FMetadata := nil;
end;

destructor TToolResult.Destroy;
begin
  if Assigned(FMetadata) then
    FMetadata.Free;
  inherited Destroy;
end;

class function TToolResult.Ok(const AContent: string): TToolResult;
begin
  Result := TToolResult.Create;
  Result.Success := True;
  Result.Content := AContent;
end;

class function TToolResult.Ok(const AContent: string; AMetadata: TJSONObject): TToolResult;
begin
  Result := TToolResult.Create;
  Result.Success := True;
  Result.Content := AContent;
  Result.Metadata := AMetadata;
end;

class function TToolResult.Error(const AError: string): TToolResult;
begin
  Result := TToolResult.Create;
  Result.Success := False;
  Result.Content := AError;
end;

{ TToolMetadata }

constructor TToolMetadata.Create;
begin
  inherited Create;
  FName := '';
  FDescription := '';
  FCategory := 'General';
  FRequiresApproval := True;
  FPriority := 0;
  FTimeoutSeconds := 30;
end;

end.
