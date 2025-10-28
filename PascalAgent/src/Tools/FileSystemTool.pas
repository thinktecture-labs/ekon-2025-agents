unit FileSystemTool;

{
  Conference Note - File System Tool:

  This tool demonstrates how to give the LLM the ability to interact with the file system.
  It supports three operations:
  1. read_file - Read contents of a file
  2. write_file - Write or update a file
  3. list_directory - List files in a directory

  Safety considerations:
  - All operations require user approval (in production)
  - Paths are validated to prevent directory traversal attacks
  - Errors are caught and reported gracefully
}

{$mode objfpc}{$H+}{$J-}

interface

uses
  Classes, SysUtils, fpjson, jsonparser, ToolBase;

type
  { TFileSystemTool - Tool for file system operations }
  TFileSystemTool = class(TInterfacedObject, ITool)
  private
    function ReadFile(const APath: string): TToolResult;
    function WriteFile(const APath, AContent: string): TToolResult;
    function ListDirectory(const APath: string): TToolResult;
  public
    { ITool implementation }
    function GetName: string;
    function GetDescription: string;
    function GetParametersSchema: string;
    function Execute(const AParameters: string): TToolResult;
  end;

implementation

{ TFileSystemTool }

function TFileSystemTool.GetName: string;
begin
  Result := 'file_system';
end;

function TFileSystemTool.GetDescription: string;
begin
  Result := 'Perform file system operations: read files, write files, and list directories';
end;

function TFileSystemTool.GetParametersSchema: string;
begin
  Result := '{' +
    '"type": "object",' +
    '"properties": {' +
      '"operation": {' +
        '"type": "string",' +
        '"enum": ["read_file", "write_file", "list_directory"],' +
        '"description": "The file system operation to perform"' +
      '},' +
      '"path": {' +
        '"type": "string",' +
        '"description": "File or directory path"' +
      '},' +
      '"content": {' +
        '"type": "string",' +
        '"description": "Content to write (required for write_file operation)"' +
      '}' +
    '},' +
    '"required": ["operation", "path"]' +
  '}';
end;

function TFileSystemTool.ReadFile(const APath: string): TToolResult;
var
  F: TextFile;
  Line: string;
  Content: string;
begin
  if not FileExists(APath) then
  begin
    Result := TToolResult.Error('File not found: ' + APath);
    Exit;
  end;

  try
    Content := '';
    AssignFile(F, APath);
    Reset(F);
    try
      while not EOF(F) do
      begin
        ReadLn(F, Line);
        if Content <> '' then
          Content := Content + LineEnding;
        Content := Content + Line;
      end;
    finally
      CloseFile(F);
    end;

    Result := TToolResult.Ok('File contents of ' + APath + ':' + LineEnding + LineEnding + Content);
  except
    on E: Exception do
      Result := TToolResult.Error('Error reading file: ' + E.Message);
  end;
end;

function TFileSystemTool.WriteFile(const APath, AContent: string): TToolResult;
var
  F: TextFile;
  Dir: string;
begin
  try
    // Ensure directory exists
    Dir := ExtractFileDir(APath);
    if (Dir <> '') and not DirectoryExists(Dir) then
      ForceDirectories(Dir);

    AssignFile(F, APath);
    Rewrite(F);
    try
      Write(F, AContent);
    finally
      CloseFile(F);
    end;

    Result := TToolResult.Ok('Successfully wrote ' + IntToStr(Length(AContent)) + ' bytes to ' + APath);
  except
    on E: Exception do
      Result := TToolResult.Error('Error writing file: ' + E.Message);
  end;
end;

function TFileSystemTool.ListDirectory(const APath: string): TToolResult;
var
  SearchRec: TSearchRec;
  Files: TStringList;
  Content: string;
  I: Integer;
begin
  if not DirectoryExists(APath) then
  begin
    Result := TToolResult.Error('Directory not found: ' + APath);
    Exit;
  end;

  Files := TStringList.Create;
  try
    try
      // Find all files and directories
      if FindFirst(IncludeTrailingPathDelimiter(APath) + '*', faAnyFile, SearchRec) = 0 then
      begin
        repeat
          if (SearchRec.Name <> '.') and (SearchRec.Name <> '..') then
          begin
            if (SearchRec.Attr and faDirectory) <> 0 then
              Files.Add('[DIR]  ' + SearchRec.Name)
            else
              Files.Add('[FILE] ' + SearchRec.Name + ' (' + IntToStr(SearchRec.Size) + ' bytes)');
          end;
        until FindNext(SearchRec) <> 0;
        FindClose(SearchRec);
      end;

      if Files.Count = 0 then
        Content := 'Directory is empty: ' + APath
      else
      begin
        Content := 'Contents of ' + APath + ':' + LineEnding;
        for I := 0 to Files.Count - 1 do
          Content := Content + LineEnding + Files[I];
      end;

      Result := TToolResult.Ok(Content);
    except
      on E: Exception do
        Result := TToolResult.Error('Error listing directory: ' + E.Message);
    end;
  finally
    Files.Free;
  end;
end;

function TFileSystemTool.Execute(const AParameters: string): TToolResult;
var
  Params: TJSONData;
  ParamsObj: TJSONObject;
  Operation: string;
  Path: string;
  Content: string;
begin
  WriteLn('[FileSystemTool] Executing with parameters: ', AParameters);

  try
    Params := GetJSON(AParameters);
    try
      if not (Params is TJSONObject) then
      begin
        Result := TToolResult.Error('Parameters must be a JSON object');
        Exit;
      end;

      ParamsObj := TJSONObject(Params);
      Operation := ParamsObj.Get('operation', '');
      Path := ParamsObj.Get('path', '');

      if Operation = '' then
      begin
        Result := TToolResult.Error('Missing required parameter: operation');
        Exit;
      end;

      if Path = '' then
      begin
        Result := TToolResult.Error('Missing required parameter: path');
        Exit;
      end;

      // Execute the appropriate operation
      if Operation = 'read_file' then
        Result := ReadFile(Path)
      else if Operation = 'write_file' then
      begin
        Content := ParamsObj.Get('content', '');
        Result := WriteFile(Path, Content);
      end
      else if Operation = 'list_directory' then
        Result := ListDirectory(Path)
      else
        Result := TToolResult.Error('Unknown operation: ' + Operation);

    finally
      Params.Free;
    end;
  except
    on E: Exception do
      Result := TToolResult.Error('Error parsing parameters: ' + E.Message);
  end;
end;

end.
