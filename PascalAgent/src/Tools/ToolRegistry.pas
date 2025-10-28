unit ToolRegistry;

{
  Conference Note - Tool Registry:

  In the C# version, tools are discovered automatically via reflection by scanning
  for classes with the [Tool] attribute. In this Pascal version, we use manual
  registration since FreePascal's RTTI capabilities are more limited.

  This demonstrates an alternative pattern for managing plugins/extensions without
  requiring advanced reflection features.
}

{$mode objfpc}{$H+}{$J-}

interface

uses
  Classes, SysUtils, fpjson, fgl, ToolBase, LLMModels;

type
  { TToolRegistry - Registry for managing available tools }
  TToolRegistry = class
  private
    type
      TToolMap = specialize TFPGMap<string, ITool>;
      TMetadataMap = specialize TFPGMap<string, TToolMetadata>;
  private
    FTools: TToolMap;
    FMetadata: TMetadataMap;
    function SanitizeFunctionName(const AName: string): string;
  public
    constructor Create;
    destructor Destroy; override;

    { Register a tool with metadata }
    procedure RegisterTool(ATool: ITool; AMetadata: TToolMetadata);

    { Get a tool by name }
    function GetTool(const AName: string): ITool;

    { Get metadata for a tool }
    function GetToolMetadata(const AName: string): TToolMetadata;

    { Get all registered tools }
    function GetAllTools: specialize TArray<ITool>;

    { Generate OpenAI-compatible tool definitions }
    function GenerateToolDefinitions: TToolDefinitionList;

    { Clear all registered tools }
    procedure Clear;

    { Get count of registered tools }
    function Count: Integer;
  end;

implementation

{ TToolRegistry }

constructor TToolRegistry.Create;
begin
  inherited Create;
  FTools := TToolMap.Create;
  FMetadata := TMetadataMap.Create;
end;

destructor TToolRegistry.Destroy;
var
  I: Integer;
begin
  // Free all metadata objects
  for I := 0 to FMetadata.Count - 1 do
    FMetadata.Data[I].Free;

  FTools.Free;
  FMetadata.Free;
  inherited Destroy;
end;

function TToolRegistry.SanitizeFunctionName(const AName: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := '';
  for I := 1 to Length(AName) do
  begin
    C := AName[I];
    if (C in ['A'..'Z', 'a'..'z', '0'..'9', '_', '-']) then
      Result := Result + C
    else
      Result := Result + '_';
  end;

  // Collapse multiple underscores
  while Pos('__', Result) > 0 do
    Result := StringReplace(Result, '__', '_', [rfReplaceAll]);

  // Trim to max length 128
  if Length(Result) > 128 then
    Result := Copy(Result, 1, 128);

  // Ensure non-empty
  if Result = '' then
    Result := 'tool';
end;

procedure TToolRegistry.RegisterTool(ATool: ITool; AMetadata: TToolMetadata);
var
  ToolName: string;
begin
  ToolName := LowerCase(ATool.Name);
  FTools.Add(ToolName, ATool);
  FMetadata.Add(ToolName, AMetadata);
  WriteLn('[ToolRegistry] Registered tool: ', ATool.Name, ' (Category: ', AMetadata.Category, ')');
end;

function TToolRegistry.GetTool(const AName: string): ITool;
var
  Index: Integer;
  SearchName: string;
  I: Integer;
  Tool: ITool;
begin
  SearchName := LowerCase(Trim(AName));

  // First try exact match
  Index := FTools.IndexOf(SearchName);
  if Index >= 0 then
  begin
    Result := FTools.Data[Index];
    Exit;
  end;

  // If not found, try matching against sanitized names
  // (LLM might call "FileSystem_Read" but tool is registered as "FileSystem.Read")
  for I := 0 to FTools.Count - 1 do
  begin
    Tool := FTools.Data[I];
    if LowerCase(SanitizeFunctionName(Tool.Name)) = SearchName then
    begin
      Result := Tool;
      Exit;
    end;
  end;

  // Not found
  Result := nil;
end;

function TToolRegistry.GetToolMetadata(const AName: string): TToolMetadata;
var
  Index: Integer;
  SearchName: string;
  I: Integer;
  Tool: ITool;
begin
  SearchName := LowerCase(Trim(AName));

  // First try exact match
  Index := FMetadata.IndexOf(SearchName);
  if Index >= 0 then
  begin
    Result := FMetadata.Data[Index];
    Exit;
  end;

  // If not found, try matching against sanitized names
  for I := 0 to FTools.Count - 1 do
  begin
    Tool := FTools.Data[I];
    if LowerCase(SanitizeFunctionName(Tool.Name)) = SearchName then
    begin
      Result := FMetadata.Data[I];
      Exit;
    end;
  end;

  // Not found
  Result := nil;
end;

function TToolRegistry.GetAllTools: specialize TArray<ITool>;
var
  I: Integer;
begin
  SetLength(Result, FTools.Count);
  for I := 0 to FTools.Count - 1 do
    Result[I] := FTools.Data[I];
end;

function TToolRegistry.GenerateToolDefinitions: TToolDefinitionList;
var
  I: Integer;
  Tool: ITool;
  ToolDef: TToolDefinition;
  Meta: TToolMetadata;
  ApiName: string;
begin
  Result := TToolDefinitionList.Create(True);

  for I := 0 to FTools.Count - 1 do
  begin
    Tool := FTools.Data[I];
    Meta := FMetadata.Data[I];

    ToolDef := TToolDefinition.Create;
    ToolDef.ToolType := 'function';

    ApiName := SanitizeFunctionName(Tool.Name);
    ToolDef.Name := ApiName;
    ToolDef.Description := Tool.Description;
    ToolDef.ParametersSchema := Tool.ParametersSchema;
    ToolDef.RequiresConfirmation := Meta.RequiresApproval;

    Result.Add(ToolDef);
  end;

  WriteLn('[ToolRegistry] Generated ', Result.Count, ' tool definitions');
end;

procedure TToolRegistry.Clear;
var
  I: Integer;
begin
  // Free all metadata objects
  for I := 0 to FMetadata.Count - 1 do
    FMetadata.Data[I].Free;

  FTools.Clear;
  FMetadata.Clear;
  WriteLn('[ToolRegistry] Cleared all registered tools');
end;

function TToolRegistry.Count: Integer;
begin
  Result := FTools.Count;
end;

end.
