unit MicrosoftMcp.Graph.Exceptions;

interface

uses
  System.SysUtils;

type
  // An HTTP status outside 2xx from Microsoft Graph. The message holds the status and Graph's error code only, never the
  // error text of Graph, because that can quote mail content. The text is kept apart for the server log.
  EGraphHttpError = class(Exception)
  private
    FStatusCode: Integer;
    FErrorCode: string;
    FRetryAfterSeconds: Integer;
    FGraphMessage: string;
    FRequestId: string;

    class function GetValueOrDefault(const Value: string; const DefaultValue: string): string; static;

    function GetShortGraphMessage: string;

  public
    constructor Create(const StatusCode: Integer; const ErrorCode: string; const RetryAfterSeconds: Integer); overload;
    constructor Create(const StatusCode: Integer; const ErrorCode: string; const RetryAfterSeconds: Integer; const GraphMessage: string; const RequestId: string); overload;

    // Status, error code, request-id and the shortened text of Graph; only for the server log, never for the client.
    function LogText: string;

    property StatusCode: Integer read FStatusCode;
    property ErrorCode: string read FErrorCode;
    // 0 when Graph sent no Retry-After in seconds.
    property RetryAfterSeconds: Integer read FRetryAfterSeconds;
    property GraphMessage: string read FGraphMessage;
    // The text of Graph shortened to 300 characters, as the log gets it.
    property ShortGraphMessage: string read GetShortGraphMessage;
    property RequestId: string read FRequestId;
  end;

implementation

resourcestring
  GraphHttpErrorFormat = 'Microsoft Graph returned HTTP %d (%s)';
  NoErrorCode = 'no error code';
  LogTextFormat = 'HTTP %d, code %s, request-id %s: %s';
  NoRequestId = 'none';
  NoGraphMessage = 'no message';

const
  MaxGraphMessageLength = 300;
  Ellipsis = '...';

{ EGraphHttpError }

class function EGraphHttpError.GetValueOrDefault(const Value: string; const DefaultValue: string): string;
begin
  if Value.Trim.IsEmpty then
    Result := DefaultValue
  else
    Result := Value;
end;

constructor EGraphHttpError.Create(const StatusCode: Integer; const ErrorCode: string; const RetryAfterSeconds: Integer);
begin
  const HasErrorCode = not ErrorCode.IsEmpty;
  if HasErrorCode then
    inherited CreateFmt(GraphHttpErrorFormat, [StatusCode, ErrorCode])
  else
    inherited CreateFmt(GraphHttpErrorFormat, [StatusCode, NoErrorCode]);

  FStatusCode := StatusCode;
  FErrorCode := ErrorCode;
  FRetryAfterSeconds := RetryAfterSeconds;
end;

constructor EGraphHttpError.Create(const StatusCode: Integer; const ErrorCode: string; const RetryAfterSeconds: Integer; const GraphMessage: string; const RequestId: string);
begin
  Create(StatusCode, ErrorCode, RetryAfterSeconds);

  FGraphMessage := GraphMessage;
  FRequestId := RequestId;
end;

function EGraphHttpError.LogText: string;
begin
  Result := Format(LogTextFormat, [FStatusCode,
                                   GetValueOrDefault(FErrorCode, NoErrorCode),
                                   GetValueOrDefault(FRequestId, NoRequestId),
                                   GetValueOrDefault(ShortGraphMessage, NoGraphMessage)]);
end;

function EGraphHttpError.GetShortGraphMessage: string;
begin
  const IsTooLong = (FGraphMessage.Length > MaxGraphMessageLength);
  if IsTooLong then
    Result := FGraphMessage.Substring(0, MaxGraphMessageLength) + Ellipsis
  else
    Result := FGraphMessage;
end;

end.
