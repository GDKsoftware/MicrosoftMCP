unit MicrosoftMcp.Tests.ToolCall;

interface

uses
  System.JSON,
  MCPServer.Types,
  MCPServer.Mrtr,
  MCPServer.Tool.Base;

type
  // The question a tool put to the user of the client, and the state the client must return with the answer.
  TToolQuestion = record
    Text: string;
    Form: string;
    RequestState: string;
  end;

  // Calls a tool the way the tools manager does, with a request context that carries the principal, and returns the
  // tools/call result ({"content":..., "structuredContent":..., "isError":...}). The caller frees the result.
  TToolCall = class
  private
    class function NewContext(const Era: TMCPProtocolEra; const Principal, CapabilitiesJson, InputResponsesJson, RequestStateJson: string): IMCPRequestContext; static;
    class function ParseObject(const Json: string): TJSONObject; static;
    class function RunIn(const Context: IMCPRequestContext; const Tool: IMCPTool; const ArgumentsJson: string): TJSONObject; static;
    class function ResultOf(const Tool: IMCPTool; const Arguments: TJSONObject): TJSONObject; static;
    class function QuestionOf(const Required: EMCPInputRequired): TToolQuestion; static;

  public
    const AskingClient = '{"elicitation":{}}';
    const Yes = '{"action":"accept","content":{"confirm":true}}';
    const No = '{"action":"decline"}';
    const Cancel = '{"action":"cancel"}';

    // A client of the current protocol that cannot show a question to its user.
    class function Run(const Tool: IMCPTool; const Principal, ArgumentsJson: string): TJSONObject; overload; static;

    // A client with the given capabilities. Raises EMCPInputRequired when the tool asks the client for input.
    class function Run(const Tool: IMCPTool; const Principal, ArgumentsJson: string; const Era: TMCPProtocolEra; const CapabilitiesJson: string): TJSONObject; overload; static;

    // The two calls of a client that cannot ask: one for the summary, one with the confirmation_token of that answer.
    class function Confirm(const Tool: IMCPTool; const Principal, ArgumentsJson: string): TJSONObject; static;

    // A client that can show a question: fails the test when the tool answers without asking.
    class function Ask(const Tool: IMCPTool; const Principal, ArgumentsJson: string): TToolQuestion; static;

    // The same client calling again with the answer of its user. Raises EMCPInputRequired when the tool asks again.
    class function Answer(const Tool: IMCPTool; const Principal, ArgumentsJson: string; const Question: TToolQuestion; const AnswerJson: string): TJSONObject; overload; static;

    // The answer and the state of a question from a client with other capabilities.
    class function Answer(const Tool: IMCPTool; const Principal, ArgumentsJson: string; const Question: TToolQuestion; const AnswerJson, CapabilitiesJson: string): TJSONObject; overload; static;

    class function IsError(const CallResult: TJSONObject): Boolean; static;
    class function Text(const CallResult: TJSONObject): string; static;
    class function Structured(const CallResult: TJSONObject): TJSONObject; static;
  end;

implementation

uses
  System.SysUtils,
  System.Rtti,
  DUnitX.TestFramework,
  MCPServer.RequestContext,
  MCPServer.Tool.Result;

const
  NoCapabilities = '{}';
  CapabilitiesMetaFormat = '{"io.modelcontextprotocol/clientCapabilities":%s}';
  AnswerFormat = '{"confirmation":%s}';
  QuestionTextPath = 'confirmation.params.message';
  QuestionFormPath = 'confirmation.params.requestedSchema';
  ConfirmationTokenMember = 'confirmation_token';

{ TToolCall }

class function TToolCall.Run(const Tool: IMCPTool; const Principal, ArgumentsJson: string): TJSONObject;
begin
  Result := Run(Tool, Principal, ArgumentsJson, TMCPProtocolEra.Modern, NoCapabilities);
end;

class function TToolCall.Run(const Tool: IMCPTool; const Principal, ArgumentsJson: string; const Era: TMCPProtocolEra; const CapabilitiesJson: string): TJSONObject;
begin
  const Context = NewContext(Era, Principal, CapabilitiesJson, '', '');

  Result := RunIn(Context, Tool, ArgumentsJson);
end;

class function TToolCall.Confirm(const Tool: IMCPTool; const Principal, ArgumentsJson: string): TJSONObject;
begin
  const FirstAnswer = Run(Tool, Principal, ArgumentsJson);
  try
    const Token = Structured(FirstAnswer).GetValue<string>(ConfirmationTokenMember);

    const Arguments = ParseObject(ArgumentsJson);
    try
      Arguments.AddPair(ConfirmationTokenMember, Token);
      Result := Run(Tool, Principal, Arguments.ToJSON);
    finally
      Arguments.Free;
    end;
  finally
    FirstAnswer.Free;
  end;
end;

class function TToolCall.Ask(const Tool: IMCPTool; const Principal, ArgumentsJson: string): TToolQuestion;
begin
  try
    const CallResult = Run(Tool, Principal, ArgumentsJson, TMCPProtocolEra.Modern, AskingClient);
    try
      Assert.Fail(Format('The tool answered without asking the user: %s', [CallResult.ToJSON]));
    finally
      CallResult.Free;
    end;
  except
    on Required: EMCPInputRequired do
      Result := QuestionOf(Required);
  end;
end;

class function TToolCall.Answer(const Tool: IMCPTool; const Principal, ArgumentsJson: string; const Question: TToolQuestion; const AnswerJson: string): TJSONObject;
begin
  Result := Answer(Tool, Principal, ArgumentsJson, Question, AnswerJson, AskingClient);
end;

class function TToolCall.Answer(const Tool: IMCPTool; const Principal, ArgumentsJson: string; const Question: TToolQuestion; const AnswerJson, CapabilitiesJson: string): TJSONObject;
begin
  const InputResponses = Format(AnswerFormat, [AnswerJson]);
  const Context = NewContext(TMCPProtocolEra.Modern, Principal, CapabilitiesJson, InputResponses, Question.RequestState);

  Result := RunIn(Context, Tool, ArgumentsJson);
end;

class function TToolCall.NewContext(const Era: TMCPProtocolEra; const Principal, CapabilitiesJson, InputResponsesJson, RequestStateJson: string): IMCPRequestContext;
begin
  const Meta = ParseObject(Format(CapabilitiesMetaFormat, [CapabilitiesJson]));
  const InputResponses = ParseObject(InputResponsesJson);
  try
    // The context copies the meta and the input responses and owns the request state.
    const RequestState = ParseObject(RequestStateJson);
    Result := TMCPRequestContext.Create(Era, MCP_LATEST_PROTOCOL_VERSION, 'tools/call', TMCPRequestId.FromNumber(1), Meta, nil, nil, nil,
                                        InputResponses, RequestState, Principal);
  finally
    InputResponses.Free;
    Meta.Free;
  end;
end;

class function TToolCall.ParseObject(const Json: string): TJSONObject;
begin
  Result := nil;
  if not Json.IsEmpty then
    Result := TJSONObject.ParseJSONValue(Json) as TJSONObject;
end;

class function TToolCall.RunIn(const Context: IMCPRequestContext; const Tool: IMCPTool; const ArgumentsJson: string): TJSONObject;
begin
  const Arguments = TJSONObject.ParseJSONValue(ArgumentsJson) as TJSONObject;
  try
    TMCPRequestContext.SetCurrent(Context);
    try
      Result := ResultOf(Tool, Arguments);
    finally
      TMCPRequestContext.SetCurrent(nil);
    end;
  finally
    Arguments.Free;
  end;
end;

class function TToolCall.ResultOf(const Tool: IMCPTool; const Arguments: TJSONObject): TJSONObject;
begin
  const Value = Tool.Execute(Arguments);

  var ToolResult: TMCPToolResult;
  if Value.IsType<TMCPToolResult> then
    ToolResult := Value.AsType<TMCPToolResult>
  else
    ToolResult := TMCPToolResult.Create.SetStructuredContent(Value.AsType<TJSONObject>);

  try
    Result := ToolResult.ToJson(TMCPProtocolEra.Modern);
  finally
    ToolResult.Free;
  end;
end;

class function TToolCall.QuestionOf(const Required: EMCPInputRequired): TToolQuestion;
begin
  const Requests = Required.Requests.ToJson;
  try
    Result.Text := Requests.GetValue<string>(QuestionTextPath);
    Result.Form := Requests.GetValue<TJSONObject>(QuestionFormPath).ToJSON;
  finally
    Requests.Free;
  end;

  Result.RequestState := Required.State.ToJSON;
end;

class function TToolCall.IsError(const CallResult: TJSONObject): Boolean;
begin
  Result := False;
  CallResult.TryGetValue<Boolean>('isError', Result);
end;

class function TToolCall.Text(const CallResult: TJSONObject): string;
begin
  Result := CallResult.GetValue<string>('content[0].text');
end;

class function TToolCall.Structured(const CallResult: TJSONObject): TJSONObject;
begin
  Result := CallResult.GetValue<TJSONObject>('structuredContent');
end;

end.
