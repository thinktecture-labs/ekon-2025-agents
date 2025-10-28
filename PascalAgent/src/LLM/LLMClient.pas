unit LLMClient;

{
  Conference Note - LLM Client Implementation:

  This unit demonstrates how to interact with OpenAI-compatible LLM APIs from FreePascal.
  Key concepts demonstrated:
  - HTTP communication with JSON payloads
  - Retry logic with exponential backoff
  - Error handling for API failures
  - Support for multiple LLM providers (OpenAI, Anthropic via OpenRouter, Ollama)
}

{$mode objfpc}{$H+}{$J-}

interface

uses
  Classes, SysUtils, fphttpclient, opensslsockets, fpjson, jsonparser, LLMModels,
  AgentConfiguration;

type
  { TLLMClient - Client for interacting with OpenAI-compatible LLM APIs }
  TLLMClient = class
  private
    FConfig: TAgentConfiguration;
    FHttpClient: TFPHTTPClient;
    procedure ConfigureHttpClient;
    function SendWithRetry(const ARequest: TChatRequest; out AResponse: TChatResponse): Boolean;
    function ShouldRetry(AStatusCode: Integer): Boolean;
  public
    constructor Create(AConfig: TAgentConfiguration);
    destructor Destroy; override;

    { Send a chat completion request (non-streaming) }
    function Complete(const ARequest: TChatRequest; out AResponse: TChatResponse): Boolean;

    { Get the appropriate model for a specific purpose }
    function GetModelForPurpose(APurpose: string): string;
  end;

implementation

{ TLLMClient }

constructor TLLMClient.Create(AConfig: TAgentConfiguration);
begin
  inherited Create;
  FConfig := AConfig;
  FHttpClient := TFPHTTPClient.Create(nil);
  ConfigureHttpClient;
end;

destructor TLLMClient.Destroy;
begin
  FHttpClient.Free;
  inherited Destroy;
end;

procedure TLLMClient.ConfigureHttpClient;
var
  BaseUrl: string;
  ApiKey: string;
  RequiresAuth: Boolean;
begin
  BaseUrl := FConfig.API.BaseUrl;
  if (BaseUrl <> '') and (BaseUrl[Length(BaseUrl)] <> '/') then
    BaseUrl := BaseUrl + '/';

  ApiKey := Trim(FConfig.API.ApiKey);

  // Determine if provider requires authentication
  RequiresAuth := (Pos('openrouter.ai', LowerCase(BaseUrl)) > 0) or
                  (Pos('api.openai.com', LowerCase(BaseUrl)) > 0);

  // Check if API key is provided for providers that require it
  if RequiresAuth and ((ApiKey = '') or (LowerCase(ApiKey) = 'none') or
     (Pos('YOUR_', UpperCase(ApiKey)) = 1)) then
  begin
    raise Exception.Create('API key is required for this provider');
  end;

  // Set authorization header if we have a key
  if (ApiKey <> '') and (LowerCase(ApiKey) <> 'none') and
     (Pos('YOUR_', UpperCase(ApiKey)) <> 1) then
  begin
    FHttpClient.AddHeader('Authorization', 'Bearer ' + ApiKey);
  end;

  // Add common headers
  FHttpClient.AddHeader('User-Agent', 'PascalAgent/1.0');
  FHttpClient.AddHeader('Content-Type', 'application/json');
  FHttpClient.AddHeader('Accept', 'application/json');

  // OpenRouter-specific headers
  if Pos('openrouter.ai', LowerCase(BaseUrl)) > 0 then
  begin
    FHttpClient.AddHeader('HTTP-Referer', 'https://github.com/gingter/Ekon-2025-fall');
    FHttpClient.AddHeader('X-Title', 'PascalAgent Demo');
  end;
end;

function TLLMClient.ShouldRetry(AStatusCode: Integer): Boolean;
begin
  // Retry on server errors (5xx), rate limiting (429), or request timeout (408)
  Result := (AStatusCode >= 500) or (AStatusCode = 429) or (AStatusCode = 408);
end;

function TLLMClient.SendWithRetry(const ARequest: TChatRequest;
  out AResponse: TChatResponse): Boolean;
var
  BaseUrl: string;
  Url: string;
  RequestJson: TJSONObject;
  RequestStr: string;
  ResponseStr: string;
  ResponseData: TJSONData;
  Attempt: Integer;
  Delay: Integer;
  Success: Boolean;
  StatusCode: Integer;
begin
  Result := False;
  AResponse := nil;
  BaseUrl := FConfig.API.BaseUrl;
  if (BaseUrl <> '') and (BaseUrl[Length(BaseUrl)] <> '/') then
    BaseUrl := BaseUrl + '/';
  Url := BaseUrl + 'chat/completions';

  // Serialize request to JSON
  RequestJson := ARequest.SaveToJSON;
  try
    RequestStr := RequestJson.AsJSON;
  finally
    RequestJson.Free;
  end;

  // Conference Note: Retry loop with exponential backoff
  // This handles transient failures like rate limiting and server overload
  Delay := FConfig.API.RetryDelayMs;
  for Attempt := 0 to FConfig.API.MaxRetries do
  begin
    try
      WriteLn('  [LLM] Sending request to ', Url, ' (attempt ', Attempt + 1, '/', FConfig.API.MaxRetries + 1, ')');

      // Send HTTP POST request
      ResponseStr := FHttpClient.FormPost(Url, RequestStr);
      StatusCode := FHttpClient.ResponseStatusCode;

      // Conference Note: Check for retryable errors
      if (Attempt < FConfig.API.MaxRetries) and ShouldRetry(StatusCode) then
      begin
        WriteLn('  [LLM] Request failed with status ', StatusCode, ', retrying in ', Delay, 'ms...');
        Sleep(Delay);
        Delay := Delay * 2;  // Exponential backoff
        Continue;
      end;

      // Check for successful response
      if StatusCode <> 200 then
      begin
        WriteLn('  [LLM] HTTP Error ', StatusCode, ': ', ResponseStr);
        Exit(False);
      end;

      // Parse response
      try
        ResponseData := GetJSON(ResponseStr);
        try
          if ResponseData is TJSONObject then
          begin
            AResponse := TChatResponse.Create;
            AResponse.LoadFromJSON(TJSONObject(ResponseData));

            // Log token usage
            if Assigned(AResponse.Usage) then
            begin
              WriteLn('  [LLM] Token usage - Prompt: ', AResponse.Usage.PromptTokens,
                      ', Completion: ', AResponse.Usage.CompletionTokens,
                      ', Total: ', AResponse.Usage.TotalTokens);
            end;

            Result := True;
            Exit;
          end
          else
          begin
            WriteLn('  [LLM] Error: Response is not a JSON object');
            Exit(False);
          end;
        finally
          ResponseData.Free;
        end;
      except
        on E: Exception do
        begin
          WriteLn('  [LLM] Error parsing response: ', E.Message);
          WriteLn('  [LLM] Response body (first 500 chars): ', Copy(ResponseStr, 1, 500));
          Exit(False);
        end;
      end;
    except
      on E: Exception do
      begin
        // Conference Note: Network-level exceptions (connection failures, timeouts)
        // are caught here and retried if we haven't exceeded the retry limit
        if Attempt < FConfig.API.MaxRetries then
        begin
          WriteLn('  [LLM] Request failed: ', E.Message, ', retrying in ', Delay, 'ms...');
          Sleep(Delay);
          Delay := Delay * 2;
          Continue;
        end
        else
        begin
          WriteLn('  [LLM] Request failed after ', FConfig.API.MaxRetries + 1, ' attempts: ', E.Message);
          Exit(False);
        end;
      end;
    end;
  end;
end;

function TLLMClient.Complete(const ARequest: TChatRequest;
  out AResponse: TChatResponse): Boolean;
begin
  WriteLn('[LLM] Sending chat completion request to model: ', ARequest.Model);
  ARequest.Stream := False;  // Ensure streaming is disabled
  Result := SendWithRetry(ARequest, AResponse);
end;

function TLLMClient.GetModelForPurpose(APurpose: string): string;
begin
  APurpose := LowerCase(APurpose);
  if APurpose = 'reasoning' then
    Result := FConfig.Models.Reasoning
  else if APurpose = 'execution' then
    Result := FConfig.Models.Execution
  else if APurpose = 'summarization' then
    Result := FConfig.Models.Summarization
  else
    Result := FConfig.Models.Execution;
end;

end.
