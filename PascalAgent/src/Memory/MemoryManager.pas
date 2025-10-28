unit MemoryManager;

{
  Conference Note - Memory Management:

  This unit manages the agent's conversation history and memory.
  Key concepts:
  - Maintains conversation context within token limits
  - Supports compaction (summarization) when limits are reached
  - Persists memory to disk for crash recovery
  - Estimates token usage for cost control
}

{$mode objfpc}{$H+}{$J-}

interface

uses
  Classes, SysUtils, fpjson, fgl, LLMModels;

type
  { TMemoryType - Type of memory entry }
  TMemoryType = (mtUser, mtAssistant, mtTool, mtSystem);

  { TMemoryEntry - Single entry in memory }
  TMemoryEntry = class
  private
    FType: TMemoryType;
    FContent: string;
    FTimestamp: TDateTime;
    FMetadata: TJSONObject;
  public
    constructor Create;
    destructor Destroy; override;

    procedure LoadFromJSON(AObject: TJSONObject);
    function SaveToJSON: TJSONObject;

    property MemoryType: TMemoryType read FType write FType;
    property Content: string read FContent write FContent;
    property Timestamp: TDateTime read FTimestamp write FTimestamp;
    property Metadata: TJSONObject read FMetadata write FMetadata;
  end;

  TMemoryEntryList = specialize TFPGObjectList<TMemoryEntry>;

  { TMemoryManager - Manages conversation memory }
  TMemoryManager = class
  private
    FEntries: TMemoryEntryList;
    FMaxTokens: Integer;
    FCompactionThreshold: Integer;
    function EstimateTokens: Integer;
  public
    constructor Create(AMaxTokens, ACompactionThreshold: Integer);
    destructor Destroy; override;

    { Add a new memory entry }
    procedure AddMemory(AEntry: TMemoryEntry);

    { Build context string from memory }
    function BuildContext(AMaxTokens: Integer): string;

    { Save memory to file }
    procedure SaveToFile(const AFileName: string);

    { Load memory from file }
    procedure LoadFromFile(const AFileName: string);

    { Clear all memory }
    procedure Clear;

    { Get number of entries }
    function Count: Integer;

    property MaxTokens: Integer read FMaxTokens write FMaxTokens;
    property CompactionThreshold: Integer read FCompactionThreshold write FCompactionThreshold;
  end;

implementation

{ TMemoryEntry }

constructor TMemoryEntry.Create;
begin
  inherited Create;
  FType := mtUser;
  FContent := '';
  FTimestamp := Now;
  FMetadata := nil;
end;

destructor TMemoryEntry.Destroy;
begin
  if Assigned(FMetadata) then
    FMetadata.Free;
  inherited Destroy;
end;

procedure TMemoryEntry.LoadFromJSON(AObject: TJSONObject);
var
  TypeStr: string;
  MetaObj: TJSONObject;
begin
  if not Assigned(AObject) then Exit;

  TypeStr := AObject.Get('type', 'user');
  if TypeStr = 'user' then FType := mtUser
  else if TypeStr = 'assistant' then FType := mtAssistant
  else if TypeStr = 'tool' then FType := mtTool
  else if TypeStr = 'system' then FType := mtSystem
  else FType := mtUser;

  FContent := AObject.Get('content', '');
  FTimestamp := Now;  // Simplified - should parse timestamp

  MetaObj := AObject.Get('metadata', TJSONObject(nil));
  if Assigned(MetaObj) then
  begin
    FMetadata := TJSONObject(MetaObj.Clone);
  end;
end;

function TMemoryEntry.SaveToJSON: TJSONObject;
var
  TypeStr: string;
begin
  Result := TJSONObject.Create;

  case FType of
    mtUser: TypeStr := 'user';
    mtAssistant: TypeStr := 'assistant';
    mtTool: TypeStr := 'tool';
    mtSystem: TypeStr := 'system';
  end;

  Result.Add('type', TypeStr);
  Result.Add('content', FContent);

  if Assigned(FMetadata) then
    Result.Add('metadata', TJSONObject(FMetadata.Clone));
end;

{ TMemoryManager }

constructor TMemoryManager.Create(AMaxTokens, ACompactionThreshold: Integer);
begin
  inherited Create;
  FEntries := TMemoryEntryList.Create(True);
  FMaxTokens := AMaxTokens;
  FCompactionThreshold := ACompactionThreshold;
end;

destructor TMemoryManager.Destroy;
begin
  FEntries.Free;
  inherited Destroy;
end;

function TMemoryManager.EstimateTokens: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to FEntries.Count - 1 do
    Result := Result + (Length(FEntries[I].Content) div 4);  // Rough estimate
end;

procedure TMemoryManager.AddMemory(AEntry: TMemoryEntry);
begin
  FEntries.Add(AEntry);

  // Conference Note: Simple compaction strategy - remove oldest entries
  // if we exceed the compaction threshold
  while EstimateTokens > FCompactionThreshold do
  begin
    if FEntries.Count > 0 then
      FEntries.Delete(0)
    else
      Break;
  end;
end;

function TMemoryManager.BuildContext(AMaxTokens: Integer): string;
var
  I: Integer;
  Entry: TMemoryEntry;
  Context: TStringList;
  TypeStr: string;
begin
  Context := TStringList.Create;
  try
    // Build context from recent memory entries
    for I := 0 to FEntries.Count - 1 do
    begin
      Entry := FEntries[I];

      case Entry.MemoryType of
        mtUser: TypeStr := 'User';
        mtAssistant: TypeStr := 'Assistant';
        mtTool: TypeStr := 'Tool';
        mtSystem: TypeStr := 'System';
      end;

      Context.Add(TypeStr + ': ' + Entry.Content);
    end;

    Result := Context.Text;
  finally
    Context.Free;
  end;
end;

procedure TMemoryManager.SaveToFile(const AFileName: string);
var
  RootObj: TJSONObject;
  EntriesArray: TJSONArray;
  I: Integer;
  JsonStr: string;
  F: TextFile;
  Dir: string;
begin
  try
    // Ensure directory exists
    Dir := ExtractFileDir(AFileName);
    if (Dir <> '') and not DirectoryExists(Dir) then
      ForceDirectories(Dir);

    RootObj := TJSONObject.Create;
    try
      EntriesArray := TJSONArray.Create;
      for I := 0 to FEntries.Count - 1 do
        EntriesArray.Add(FEntries[I].SaveToJSON);

      RootObj.Add('entries', EntriesArray);
      JsonStr := RootObj.FormatJSON;

      AssignFile(F, AFileName);
      Rewrite(F);
      try
        Write(F, JsonStr);
      finally
        CloseFile(F);
      end;
    finally
      RootObj.Free;
    end;
  except
    on E: Exception do
      WriteLn('[MemoryManager] Error saving memory: ', E.Message);
  end;
end;

procedure TMemoryManager.LoadFromFile(const AFileName: string);
var
  F: TextFile;
  Line: string;
  JsonStr: string;
  JsonData: TJSONData;
  RootObj: TJSONObject;
  EntriesArray: TJSONArray;
  I: Integer;
  Entry: TMemoryEntry;
begin
  if not FileExists(AFileName) then
    Exit;

  try
    JsonStr := '';
    AssignFile(F, AFileName);
    Reset(F);
    try
      while not EOF(F) do
      begin
        ReadLn(F, Line);
        JsonStr := JsonStr + Line;
      end;
    finally
      CloseFile(F);
    end;

    JsonData := GetJSON(JsonStr);
    try
      if JsonData is TJSONObject then
      begin
        RootObj := TJSONObject(JsonData);
        EntriesArray := RootObj.Get('entries', TJSONArray(nil));

        if Assigned(EntriesArray) then
        begin
          FEntries.Clear;
          for I := 0 to EntriesArray.Count - 1 do
          begin
            if EntriesArray.Items[I] is TJSONObject then
            begin
              Entry := TMemoryEntry.Create;
              Entry.LoadFromJSON(TJSONObject(EntriesArray.Items[I]));
              FEntries.Add(Entry);
            end;
          end;
        end;
      end;
    finally
      JsonData.Free;
    end;

    WriteLn('[MemoryManager] Loaded ', FEntries.Count, ' memory entries from ', AFileName);
  except
    on E: Exception do
      WriteLn('[MemoryManager] Error loading memory: ', E.Message);
  end;
end;

procedure TMemoryManager.Clear;
begin
  FEntries.Clear;
end;

function TMemoryManager.Count: Integer;
begin
  Result := FEntries.Count;
end;

end.
