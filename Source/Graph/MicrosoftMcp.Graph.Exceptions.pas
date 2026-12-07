unit MicrosoftMcp.Graph.Exceptions;

interface

uses
  System.SysUtils;

type
  // An HTTP status outside 2xx from Microsoft Graph. The message holds the status and Graph's error code only, never the
  // error text of Graph, because that can quote mail content. The text is kept apart, shortened, for the server log.
  EGraphHttpError = class(Exception)
  private
    FStatusCode: Integer;
    FErrorCode: string;
    FRetryAfterSeconds: Integer;
    FGraphMessage: string;
    FRequestId: string;

    class function ValueOr(const Value: string; const Fallback: string): string; static;

  public
    constructor Create(const StatusCode: Integer; const ErrorCode: string; const RetryAfterSeconds: Integer; const GraphMessage: string = ''; const RequestId: string = '');

    // Status, error code, request-id and the shortened text of Graph; only for the server log, never for the client.
    function LogText: string;

    property StatusCode: Integer read FStatusCode;
    property ErrorCode: string read FErrorCode;
    // 0 when Graph sent no Retry-After in seconds.
    property RetryAfterSeconds: Integer read FRetryAfterSeconds;
    property GraphMessage: string read FGraphMessage;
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

constructor EGraphHttpError.Create(const StatusCode: Integer; const ErrorCode: string; const RetryAfterSeconds: Integer; const GraphMessage: string; const RequestId: string);
begin
  const HasErrorCode = not ErrorCode.IsEmpty;
  if HasErrorCode then
    inherited CreateFmt(GraphHttpErrorFormat, [StatusCode, ErrorCode])
  else
    inherited CreateFmt(GraphHttpErrorFormat, [StatusCode, NoErrorCode]);

  FStatusCode := StatusCode;
  FErrorCode := ErrorCode;
  FRetryAfterSeconds := RetryAfterSeconds;
  FRequestId := RequestId;

  const IsTooLong = (GraphMessage.Length > MaxGraphMessageLength);
  if IsTooLong then
    FGraphMessage := GraphMessage.Substring(0, MaxGraphMessageLength) + Ellipsis
  else
    FGraphMessage := GraphMessage;
end;

function EGraphHttpError.LogText: string;
begin
  Result := Format(LogTextFormat, [FStatusCode, ValueOr(FErrorCode, NoErrorCode), ValueOr(FRequestId, NoRequestId), ValueOr(FGraphMessage, NoGraphMessage)]);
end;

class function EGraphHttpError.ValueOr(const Value: string; const Fallback: string): string;
begin
  if Value.IsEmpty then
    Result := Fallback
  else
    Result := Value;
end;

end.
