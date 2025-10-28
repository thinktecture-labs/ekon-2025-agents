unit FileSystemWriteTool;

{
  Conference Note - File System Write Tool:

  This tool allows the agent to write content to files.
  Separate from Read tool for granular approval control.

  Security: User can approve reading but deny writing
}

{$mode objfpc}{$H+}{$J-}

interface

uses
  Classes, SysUtils, fpjson, jsonparser, ToolBase;

type
  { TFileSystemWriteTool - Tool for writing files }
  TFileSystemWriteTool = class(TInterfacedObject, ITool)
  public
    { ITool implementation }
    function GetName: string;
    function GetDescription: string;
    function GetParametersSchema: string;
    function Execute(const AParameters: string): TToolResult;
  end;

implementation

{ TFileSystemWriteTool }

function TFileSystemWriteTool.GetName: string;
begin
  Result := 'FileSystem.Write';
end;

function TFileSystemWriteTool.GetDescription: string;
begin
  Result := 'Write content to a file on the local file system';
end;

function TFileSystemWriteTool.GetParametersSchema: string;
begin
  Result := '{' +
    '"type": "object",' +
    '"properties": {' +
      '"path": {' +
        '"type": "string",' +
        '"description": "Path to the file to write"' +
      '},' +
      '"content": {' +
        '"type": "string",' +
        '"description": "Content to write to the file"' +
      '}' +
    '},' +
    '"required": ["path", "content"]' +
  '}';
end;

function TFileSystemWriteTool.Execute(const AParameters: string): TToolResult;
var
  Params: TJSONData;
  ParamsObj: TJSONObject;
  Path: string;
  Content: string;
  F: TextFile;
  Dir: string;
begin
  WriteLn('[FileSystem.Write] Executing with parameters: ', AParameters);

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
      Content := ParamsObj.Get('content', '');

      if Path = '' then
      begin
        Result := TToolResult.Error('Missing required parameter: path');
        Exit;
      end;

      if Content = '' then
      begin
        Result := TToolResult.Error('Missing required parameter: content');
        Exit;
      end;

      // Write the file
      try
        // Ensure directory exists
        Dir := ExtractFileDir(Path);
        if (Dir <> '') and not DirectoryExists(Dir) then
          ForceDirectories(Dir);

        AssignFile(F, Path);
        Rewrite(F);
        try
          Write(F, Content);
        finally
          CloseFile(F);
        end;

        WriteLn('[FileSystem.Write] Successfully wrote ', Length(Content), ' bytes to ', Path);
        Result := TToolResult.Ok('Successfully wrote ' + IntToStr(Length(Content)) + ' bytes to ' + Path);
      except
        on E: Exception do
          Result := TToolResult.Error('Error writing file: ' + E.Message);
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
