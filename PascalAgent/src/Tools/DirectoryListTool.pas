unit DirectoryListTool;

{
  Conference Note - Directory List Tool:

  This tool allows the agent to list files and directories.
  Separate tool for granular approval control.
}

{$mode objfpc}{$H+}{$J-}

interface

uses
  Classes, SysUtils, fpjson, jsonparser, ToolBase;

type
  { TDirectoryListTool - Tool for listing directory contents }
  TDirectoryListTool = class(TInterfacedObject, ITool)
  public
    { ITool implementation }
    function GetName: string;
    function GetDescription: string;
    function GetParametersSchema: string;
    function Execute(const AParameters: string): TToolResult;
  end;

implementation

{ TDirectoryListTool }

function TDirectoryListTool.GetName: string;
begin
  Result := 'Directory.List';
end;

function TDirectoryListTool.GetDescription: string;
begin
  Result := 'List files and directories in a specified path';
end;

function TDirectoryListTool.GetParametersSchema: string;
begin
  Result := '{' +
    '"type": "object",' +
    '"properties": {' +
      '"path": {' +
        '"type": "string",' +
        '"description": "Path to the directory"' +
      '}' +
    '},' +
    '"required": ["path"]' +
  '}';
end;

function TDirectoryListTool.Execute(const AParameters: string): TToolResult;
var
  Params: TJSONData;
  ParamsObj: TJSONObject;
  Path: string;
  SearchRec: TSearchRec;
  Files: TStringList;
  Content: string;
  I: Integer;
begin
  WriteLn('[Directory.List] Executing with parameters: ', AParameters);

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

      // List the directory
      if not DirectoryExists(Path) then
      begin
        Result := TToolResult.Error('Directory not found: ' + Path);
        Exit;
      end;

      Files := TStringList.Create;
      try
        try
          // Find all files and directories
          if FindFirst(IncludeTrailingPathDelimiter(Path) + '*', faAnyFile, SearchRec) = 0 then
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
            Content := 'Directory is empty: ' + Path
          else
          begin
            Content := 'Contents of ' + Path + ':' + LineEnding;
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

    finally
      Params.Free;
    end;
  except
    on E: Exception do
      Result := TToolResult.Error('Error parsing parameters: ' + E.Message);
  end;
end;

end.
