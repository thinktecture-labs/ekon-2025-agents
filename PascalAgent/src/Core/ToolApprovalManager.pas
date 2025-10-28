unit ToolApprovalManager;

{
  Conference Note - Tool Approval System:

  This unit implements a production-grade tool approval system that gives users
  fine-grained control over agent actions:

  1. Approval Options:
     - [Y] Approve once - Tool runs this time only
     - [A] Always approve - Tool auto-approved for entire session
     - [N] Deny once - Tool denied this time only
     - [D] Always deny - Tool blocked for entire session
     - [?] Help - Show security information

  2. Session State:
     - Tracks approval decisions in memory during current session
     - "Always" decisions skip future prompts to avoid approval fatigue
     - Denial feedback sent back to LLM for better responses

  3. State Persistence:
     - All approval decisions persisted to agent state JSON
     - Survives crashes and restarts
     - Audit trail of user decisions

  This matches the C# EkonAgent implementation exactly.
}

{$mode objfpc}{$H+}{$J-}

interface

uses
  Classes, SysUtils, fpjson, jsonparser, fgl;

type
  { TToolApprovalResult - Result of an approval request }
  TToolApprovalResult = record
    Approved: Boolean;
    Reason: string;
    RememberChoice: Boolean;  // True for session-wide decisions
    AlternativeAction: string;
  end;

  { TApprovalStatus - Session-wide approval state for a tool }
  TApprovalStatus = class
  public
    AlwaysApprove: Boolean;
    AlwaysDeny: Boolean;
    DenyReason: string;
    Timestamp: TDateTime;
    UsageCount: Integer;

    constructor Create;
    procedure LoadFromJSON(AObject: TJSONObject);
    function SaveToJSON: TJSONObject;
  end;

  TApprovalStatusMap = specialize TFPGMap<string, TApprovalStatus>;

  { TToolApprovalManager - Manages tool approval requests }
  TToolApprovalManager = class
  private
    FSessionApprovals: TApprovalStatusMap;  // Session-wide decisions
    FRequireApproval: Boolean;

    function PromptUserForApproval(const AToolName, AToolDesc, AParams: string): TToolApprovalResult;
    procedure ShowToolHelp(const AToolName: string);
    function PrettyPrintJSON(const AJson: string): string;
  public
    constructor Create(ARequireApproval: Boolean);
    destructor Destroy; override;

    { Request approval for a tool execution }
    function RequestApproval(const AToolName, AToolDesc, AParams: string): TToolApprovalResult;

    { Pre-approve a tool (bypasses prompts) }
    procedure PreApprove(const AToolName: string);

    { Pre-deny a tool (always blocks) }
    procedure PreDeny(const AToolName: string);

    { Clear all session approvals }
    procedure ClearSession;

    { Get current session approvals for state persistence }
    function GetSessionApprovals: TJSONObject;

    { Load session approvals from saved state }
    procedure LoadSessionApprovals(AObject: TJSONObject);
  end;

implementation

{ TApprovalStatus }

constructor TApprovalStatus.Create;
begin
  inherited Create;
  AlwaysApprove := False;
  AlwaysDeny := False;
  DenyReason := '';
  Timestamp := Now;
  UsageCount := 0;
end;

procedure TApprovalStatus.LoadFromJSON(AObject: TJSONObject);
begin
  AlwaysApprove := AObject.Get('AlwaysApprove', False);
  AlwaysDeny := AObject.Get('AlwaysDeny', False);
  DenyReason := AObject.Get('DenyReason', '');
  UsageCount := AObject.Get('UsageCount', 0);
  // Note: Timestamp serialization could be added if needed
end;

function TApprovalStatus.SaveToJSON: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('AlwaysApprove', AlwaysApprove);
  Result.Add('AlwaysDeny', AlwaysDeny);
  Result.Add('DenyReason', DenyReason);
  Result.Add('UsageCount', UsageCount);
end;

{ TToolApprovalManager }

constructor TToolApprovalManager.Create(ARequireApproval: Boolean);
begin
  inherited Create;
  FSessionApprovals := TApprovalStatusMap.Create;
  FRequireApproval := ARequireApproval;
end;

destructor TToolApprovalManager.Destroy;
var
  I: Integer;
begin
  // Free all approval status objects
  for I := 0 to FSessionApprovals.Count - 1 do
    FSessionApprovals.Data[I].Free;
  FSessionApprovals.Free;
  inherited Destroy;
end;

function TToolApprovalManager.PrettyPrintJSON(const AJson: string): string;
var
  Parser: TJSONParser;
  Data: TJSONData;
  I: Integer;
begin
  // Try to parse and pretty-print JSON, fall back to raw string on error
  try
    Parser := TJSONParser.Create(AJson);
    try
      Data := Parser.Parse;
      try
        Result := Data.FormatJSON([], 2);
      finally
        Data.Free;
      end;
    finally
      Parser.Free;
    end;
  except
    // If parsing fails, just return the original
    Result := AJson;
  end;
end;

procedure TToolApprovalManager.ShowToolHelp(const AToolName: string);
begin
  WriteLn;
  WriteLn('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
  WriteLn('ℹ️  Tool Security Information');
  WriteLn('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
  WriteLn('Tool: ', AToolName);
  WriteLn;

  // Provide tool-specific security guidance
  if AToolName = 'file_system' then
  begin
    WriteLn('Security Considerations:');
    WriteLn('  • Can read and write files on your system');
    WriteLn('  • Verify paths before approving');
    WriteLn('  • Check file contents are appropriate');
    WriteLn('  • Sensitive files should be denied');
  end
  else if AToolName = 'web_request' then
  begin
    WriteLn('Security Considerations:');
    WriteLn('  • Makes HTTP requests to external URLs');
    WriteLn('  • Verify URLs are trusted sources');
    WriteLn('  • Check if data being sent is appropriate');
    WriteLn('  • Untrusted sites should be denied');
  end
  else
  begin
    WriteLn('Security Considerations:');
    WriteLn('  • Review tool parameters carefully');
    WriteLn('  • Deny if unsure about the action');
    WriteLn('  • Use "Always deny" to block risky tools');
  end;

  WriteLn;
  WriteLn('Approval Options:');
  WriteLn('  [Y] Approve once - Run tool this time only');
  WriteLn('  [A] Always approve - Auto-approve for this session');
  WriteLn('  [N] Deny once - Deny this time, ask again later');
  WriteLn('  [D] Always deny - Block tool for entire session');
  WriteLn('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
  WriteLn;
end;

function TToolApprovalManager.PromptUserForApproval(
  const AToolName, AToolDesc, AParams: string): TToolApprovalResult;
var
  Choice: string;
  Reason: string;
  Status: TApprovalStatus;
  PrettyParams: string;
begin
  // Initialize result
  Result.Approved := False;
  Result.Reason := '';
  Result.RememberChoice := False;
  Result.AlternativeAction := '';

  // Pretty-print parameters
  PrettyParams := PrettyPrintJSON(AParams);

  // Show approval prompt (matches C# format)
  while True do
  begin
    WriteLn;
    WriteLn('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
    WriteLn('🔧 Tool Approval Required');
    WriteLn('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
    WriteLn('Tool: ', AToolName);
    WriteLn('Description: ', AToolDesc);
    WriteLn('Parameters:');
    WriteLn(PrettyParams);
    WriteLn;
    WriteLn('Choose an option:');
    WriteLn('  [Y] Approve once');
    WriteLn('  [A] Always approve this tool (this session)');
    WriteLn('  [N] Deny once');
    WriteLn('  [D] Always deny this tool (this session)');
    WriteLn('  [?] More information');
    Write('Your choice (Y/A/N/D/?): ');

    ReadLn(Choice);
    Choice := UpperCase(Trim(Choice));

    case Choice of
      'Y', 'YES':
        begin
          Result.Approved := True;
          Result.RememberChoice := False;
          Exit;
        end;

      'A', 'ALWAYS':
        begin
          Status := TApprovalStatus.Create;
          Status.AlwaysApprove := True;
          Status.Timestamp := Now;
          FSessionApprovals.Add(AToolName, Status);

          Result.Approved := True;
          Result.RememberChoice := True;
          WriteLn('[Approval] Tool "', AToolName, '" will be auto-approved for this session');
          Exit;
        end;

      'N', 'NO':
        begin
          WriteLn;
          Write('Reason for denial (optional, press Enter to skip): ');
          ReadLn(Reason);
          Reason := Trim(Reason);

          Result.Approved := False;
          Result.RememberChoice := False;
          if Reason <> '' then
            Result.Reason := Reason
          else
            Result.Reason := 'Denied by user';
          Exit;
        end;

      'D', 'DENY':
        begin
          WriteLn;
          Write('Reason for denial (optional, press Enter to skip): ');
          ReadLn(Reason);
          Reason := Trim(Reason);

          Status := TApprovalStatus.Create;
          Status.AlwaysDeny := True;
          Status.DenyReason := Reason;
          Status.Timestamp := Now;
          FSessionApprovals.Add(AToolName, Status);

          Result.Approved := False;
          Result.RememberChoice := True;
          if Reason <> '' then
            Result.Reason := Reason
          else
            Result.Reason := 'Always denied by user';

          WriteLn('[Approval] Tool "', AToolName, '" will be blocked for this session');
          Exit;
        end;

      '?', 'HELP':
        begin
          ShowToolHelp(AToolName);
          // Loop continues to show prompt again
        end;

      else
        begin
          WriteLn('Invalid choice. Please enter Y, A, N, D, or ?');
          // Loop continues
        end;
    end;
  end;
end;

function TToolApprovalManager.RequestApproval(
  const AToolName, AToolDesc, AParams: string): TToolApprovalResult;
var
  Index: Integer;
  Status: TApprovalStatus;
begin
  // If approval not required, auto-approve
  if not FRequireApproval then
  begin
    WriteLn('[Approval] Auto-approving tool: ', AToolName);
    Result.Approved := True;
    Result.RememberChoice := False;
    Result.Reason := '';
    Exit;
  end;

  // Check session approvals
  Index := FSessionApprovals.IndexOf(AToolName);
  if Index >= 0 then
  begin
    Status := FSessionApprovals.Data[Index];
    Status.UsageCount := Status.UsageCount + 1;

    if Status.AlwaysApprove then
    begin
      WriteLn('[Approval] Tool "', AToolName, '" is session-approved (usage #', Status.UsageCount, ')');
      Result.Approved := True;
      Result.RememberChoice := True;
      Result.Reason := '';
      Exit;
    end;

    if Status.AlwaysDeny then
    begin
      WriteLn('[Approval] Tool "', AToolName, '" is session-denied (usage #', Status.UsageCount, ')');
      Result.Approved := False;
      Result.RememberChoice := True;
      Result.Reason := Status.DenyReason;
      if Result.Reason = '' then
        Result.Reason := 'Tool blocked by user';
      Exit;
    end;
  end;

  // No session decision found, prompt user
  Result := PromptUserForApproval(AToolName, AToolDesc, AParams);
end;

procedure TToolApprovalManager.PreApprove(const AToolName: string);
var
  Status: TApprovalStatus;
begin
  Status := TApprovalStatus.Create;
  Status.AlwaysApprove := True;
  Status.Timestamp := Now;
  FSessionApprovals.Add(AToolName, Status);
  WriteLn('[Approval] Pre-approved tool: ', AToolName);
end;

procedure TToolApprovalManager.PreDeny(const AToolName: string);
var
  Status: TApprovalStatus;
begin
  Status := TApprovalStatus.Create;
  Status.AlwaysDeny := True;
  Status.Timestamp := Now;
  FSessionApprovals.Add(AToolName, Status);
  WriteLn('[Approval] Pre-denied tool: ', AToolName);
end;

procedure TToolApprovalManager.ClearSession;
var
  I: Integer;
begin
  for I := 0 to FSessionApprovals.Count - 1 do
    FSessionApprovals.Data[I].Free;
  FSessionApprovals.Clear;
  WriteLn('[Approval] Session approvals cleared');
end;

function TToolApprovalManager.GetSessionApprovals: TJSONObject;
var
  I: Integer;
  ToolName: string;
  Status: TApprovalStatus;
begin
  Result := TJSONObject.Create;
  for I := 0 to FSessionApprovals.Count - 1 do
  begin
    ToolName := FSessionApprovals.Keys[I];
    Status := FSessionApprovals.Data[I];
    Result.Add(ToolName, Status.SaveToJSON);
  end;
end;

procedure TToolApprovalManager.LoadSessionApprovals(AObject: TJSONObject);
var
  I: Integer;
  ToolName: string;
  Status: TApprovalStatus;
  StatusObj: TJSONObject;
begin
  ClearSession;

  if AObject = nil then
    Exit;

  for I := 0 to AObject.Count - 1 do
  begin
    ToolName := AObject.Names[I];
    if AObject.Items[I] is TJSONObject then
    begin
      StatusObj := TJSONObject(AObject.Items[I]);
      Status := TApprovalStatus.Create;
      Status.LoadFromJSON(StatusObj);
      FSessionApprovals.Add(ToolName, Status);
    end;
  end;

  WriteLn('[Approval] Loaded ', FSessionApprovals.Count, ' session approval(s)');
end;

end.
