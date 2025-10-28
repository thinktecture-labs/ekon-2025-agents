unit FileSystemReadTool;

{
  Conference Note - File System Read Tool:

  This tool allows the agent to read files from the local file system.
  In the C# EkonAgent, this is a separate tool from Write and List.

  This separation allows for granular approval:
  - User can approve reading but not writing
  - Each tool has its own approval state
}

{$mode objfpc}{$H+}{$J-}

interface

uses
  Classes, SysUtils, fpjson, jsonparser, ToolBase;

type
  { TFileSystemReadTool - Tool for reading files }
  TFileSystemReadTool = class(TInterfacedObject, ITool)
  public
    { ITool implementation }
    function GetName: string;
    function GetDescription: string;
    function GetParametersSchema: string;
    function Execute(const AParameters: string): TToolResult;
  end;

implementation

{ TFileSystemReadTool }

function TFileSystemReadTool.GetName: string;
begin
  Result := 'FileSystem.Read';
end;

function TFileSystemReadTool.GetDescription: string;
begin
  Result := 'Read content from a file on the local file system';
end;

function TFileSystemReadTool.GetParametersSchema: string;
begin
  Result := '{' +
    '"type": "object",' +
    '"properties": {' +
      '"path": {' +
        '"type": "string",' +
        '"description": "Path to the file to read"' +
      '}' +
    '},' +
    '"required": ["path"]' +
  '}';
end;

function TFileSystemReadTool.Execute(const AParameters: string): TToolResult;
var
  Params: TJSONData;
  ParamsObj: TJSONObject;
  Path: string;
  F: TextFile;
  Line: string;
  Content: string;
begin
  WriteLn('[FileSystem.Read] Executing with parameters: ', AParameters);

  try
    Params := GetJSON(AParameters);
    try
      if not (Params is TJSONObject) then
      begin
        Result := TToolResult.Error('Parameters must be a JSON object');
        Exit;
      end;

      ParamsObj := TJSONObject(Params);
      Path := ParamsObj.Get('path', '');

      if Path = '' then
      begin
        Result := TToolResult.Error('Missing required parameter: path');
        Exit;
      end;

      // Read the file
      if not FileExists(Path) then
      begin
        Result := TToolResult.Error('File not found: ' + Path);
        Exit;
      end;

      try
        Content := '';
        AssignFile(F, Path);
        System.Reset(F);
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

        Result := TToolResult.Ok('File contents of ' + Path + ':' + LineEnding + LineEnding + Content);
      except
        on E: Exception do
          Result := TToolResult.Error('Error reading file: ' + E.Message);
      end;

    finally
      Params.Free;
    end;
  except
    on E: Exception do
      Result := TToolResult.Error('Error parsing parameters: ' + E.Message);
  end;
end;

end.
