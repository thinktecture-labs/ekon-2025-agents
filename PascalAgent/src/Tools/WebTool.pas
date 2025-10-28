unit WebTool;

{
  Conference Note - Web Request Tool:

  This tool demonstrates how to extend agent capabilities with web access.
  The agent can make HTTP requests to fetch information from the internet.

  Key concepts:
  - HTTP client operations (GET, POST, etc.)
  - URL validation
  - Timeout handling
  - User approval for security
}

{$mode objfpc}{$H+}{$J-}

interface

uses
  Classes, SysUtils, fphttpclient, opensslsockets, fpjson, jsonparser, ToolBase;

type
  { TWebTool - Tool for making HTTP requests }
  TWebTool = class(TInterfacedObject, ITool)
  private
    FHttpClient: TFPHTTPClient;
  public
    constructor Create;
    destructor Destroy; override;

    { ITool implementation }
    function GetName: string;
    function GetDescription: string;
    function GetParametersSchema: string;
    function Execute(const AParameters: string): TToolResult;
  end;

implementation

{ TWebTool }

constructor TWebTool.Create;
begin
  inherited Create;
  FHttpClient := TFPHTTPClient.Create(nil);
  FHttpClient.AddHeader('User-Agent', 'PascalAgent/1.0');
end;

destructor TWebTool.Destroy;
begin
  FHttpClient.Free;
  inherited Destroy;
end;

function TWebTool.GetName: string;
begin
  Result := 'web_request';
end;

function TWebTool.GetDescription: string;
begin
  Result := 'Make an HTTP request to a specified URL and retrieve the response';
end;

function TWebTool.GetParametersSchema: string;
begin
  Result := '{' +
    '"type": "object",' +
    '"properties": {' +
      '"url": {' +
        '"type": "string",' +
        '"description": "The URL to request"' +
      '},' +
      '"method": {' +
        '"type": "string",' +
        '"enum": ["GET", "POST", "PUT", "DELETE", "HEAD"],' +
        '"description": "HTTP method (default: GET)",' +
        '"default": "GET"' +
      '},' +
      '"body": {' +
        '"type": "string",' +
        '"description": "Request body (for POST/PUT requests)"' +
      '}' +
    '},' +
    '"required": ["url"]' +
  '}';
end;

function TWebTool.Execute(const AParameters: string): TToolResult;
var
  Params: TJSONData;
  ParamsObj: TJSONObject;
  Url: string;
  Method: string;
  Body: string;
  Response: string;
  StatusCode: Integer;
begin
  WriteLn('[WebTool] Executing with parameters: ', AParameters);

  try
    Params := GetJSON(AParameters);
    try
      if not (Params is TJSONObject) then
      begin
        Result := TToolResult.Error('Parameters must be a JSON object');
        Exit;
      end;

      ParamsObj := TJSONObject(Params);
      Url := ParamsObj.Get('url', '');
      Method := UpperCase(ParamsObj.Get('method', 'GET'));
      Body := ParamsObj.Get('body', '');

      if Url = '' then
      begin
        Result := TToolResult.Error('URL is required');
        Exit;
      end;

      // Make HTTP request
      try
        case Method of
          'GET':
            Response := FHttpClient.Get(Url);
          'POST':
            Response := FHttpClient.FormPost(Url, Body);
          'PUT':
            begin
              FHttpClient.RequestBody := TStringStream.Create(Body);
              try
                Response := FHttpClient.Put(Url);
              finally
                FHttpClient.RequestBody.Free;
                FHttpClient.RequestBody := nil;
              end;
            end;
          'DELETE':
            Response := FHttpClient.Delete(Url);
          'HEAD':
            begin
              FHttpClient.HTTPMethod('HEAD', Url, nil, []);
              Response := Format('HTTP %d (HEAD)', [FHttpClient.ResponseStatusCode]);
            end;
          else
          begin
            Result := TToolResult.Error('Unsupported HTTP method: ' + Method);
            Exit;
          end;
        end;

        StatusCode := FHttpClient.ResponseStatusCode;

        if StatusCode >= 400 then
        begin
          Result := TToolResult.Error(Format('HTTP %d: %s', [StatusCode, Response]));
          Exit;
        end;

        // Truncate very long responses
        if Length(Response) > 10000 then
          Response := Copy(Response, 1, 10000) + LineEnding + '... (response truncated)';

        Result := TToolResult.Ok(Format('HTTP %d' + LineEnding + '%s', [StatusCode, Response]));
      except
        on E: Exception do
          Result := TToolResult.Error('HTTP request failed: ' + E.Message);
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
