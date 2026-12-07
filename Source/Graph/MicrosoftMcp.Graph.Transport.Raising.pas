unit MicrosoftMcp.Graph.Transport.Raising;

interface

uses
  System.JSON,
  MSGraph.Graph.Http.Types,
  MSGraph.Graph.Http.Interfaces,
  MicrosoftMcp.Graph.Exceptions;

type
  // TGraphHttpClient turns an HTTP error into a JSON object {"error": "..."} that the higher-level clients of
  // Microsoft365-4D sometimes read as an empty result. This transport raises EGraphHttpError before the client sees the
  // response, so no tool can miss a failure.
  //
  // HTTP 413 passes through: TAttachmentUploader answers it by switching to an upload session.
  TRaisingGraphTransport = class(TInterfacedObject, IGraphHttpTransport)
  private
    FInnerTransport: IGraphHttpTransport;

    class function CreateHttpError(const Response: TGraphHttpResponse): EGraphHttpError; static;
    class function ReadRequestId(const Response: TGraphHttpResponse; const ErrorObject: TJSONObject): string; static;
    class function ReadRetryAfter(const Response: TGraphHttpResponse): Integer; static;

    function Checked(const Response: TGraphHttpResponse): TGraphHttpResponse;

  public
    constructor Create(const Transport: IGraphHttpTransport);

    function Execute(const Request: TGraphHttpRequest): TGraphHttpResponse;
    function ExecuteBinary(const Request: TGraphHttpRequest): TGraphHttpResponse;
  end;

implementation

uses
  System.SysUtils;

const
  StatusRequestEntityTooLarge = 413;
  ErrorMember = 'error';
  CodeMember = 'code';
  MessageMember = 'message';
  InnerErrorMember = 'innerError';
  RequestIdMember = 'request-id';
  RequestIdHeader = 'request-id';
  RetryAfterHeader = 'Retry-After';
  NoRetryAfter = 0;

{ TRaisingGraphTransport }

class function TRaisingGraphTransport.CreateHttpError(const Response: TGraphHttpResponse): EGraphHttpError;
begin
  var ErrorCode := '';
  var GraphMessage := '';
  var ErrorObject: TJSONObject := nil;

  const Parsed = TJSONObject.ParseJSONValue(Response.Content);
  try
    const HasErrorObject = ((Parsed is TJSONObject) and TJSONObject(Parsed).TryGetValue<TJSONObject>(ErrorMember, ErrorObject));
    if HasErrorObject then
    begin
      ErrorObject.TryGetValue<string>(CodeMember, ErrorCode);
      ErrorObject.TryGetValue<string>(MessageMember, GraphMessage);
    end;

    Result := EGraphHttpError.Create(Response.StatusCode, ErrorCode, ReadRetryAfter(Response), GraphMessage, ReadRequestId(Response, ErrorObject));
  finally
    Parsed.Free;
  end;
end;

class function TRaisingGraphTransport.ReadRequestId(const Response: TGraphHttpResponse; const ErrorObject: TJSONObject): string;
begin
  Result := Response.HeaderValue(RequestIdHeader).Trim;
  if not Result.IsEmpty then
    Exit;

  var InnerError: TJSONObject := nil;
  const HasInnerError = (Assigned(ErrorObject) and ErrorObject.TryGetValue<TJSONObject>(InnerErrorMember, InnerError));
  if HasInnerError then
    InnerError.TryGetValue<string>(RequestIdMember, Result);
end;

class function TRaisingGraphTransport.ReadRetryAfter(const Response: TGraphHttpResponse): Integer;
begin
  // Retry-After can also be an HTTP date; the wait is then unknown.
  const HeaderValue = Response.HeaderValue(RetryAfterHeader).Trim;
  Result := StrToIntDef(HeaderValue, NoRetryAfter);
end;

constructor TRaisingGraphTransport.Create(const Transport: IGraphHttpTransport);
begin
  inherited Create;

  FInnerTransport := Transport;
end;

function TRaisingGraphTransport.Execute(const Request: TGraphHttpRequest): TGraphHttpResponse;
begin
  Result := Checked(FInnerTransport.Execute(Request));
end;

function TRaisingGraphTransport.ExecuteBinary(const Request: TGraphHttpRequest): TGraphHttpResponse;
begin
  Result := Checked(FInnerTransport.ExecuteBinary(Request));
end;

function TRaisingGraphTransport.Checked(const Response: TGraphHttpResponse): TGraphHttpResponse;
begin
  const PassesThrough = (Response.IsSuccess or (Response.StatusCode = StatusRequestEntityTooLarge));
  if not PassesThrough then
    raise CreateHttpError(Response);

  Result := Response;
end;

end.
