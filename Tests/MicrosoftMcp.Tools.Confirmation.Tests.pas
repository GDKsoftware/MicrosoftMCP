unit MicrosoftMcp.Tools.Confirmation.Tests;

interface

uses
  DUnitX.TestFramework,
  System.JSON,
  MCPServer.Types,
  MCPServer.Tool.Base,
  MCPServer.JsonRpcProcessor,
  MicrosoftMcp.Mailbox.Interfaces,
  MicrosoftMcp.Tools.Services.Interfaces,
  MicrosoftMcp.Fakes.Clock,
  MicrosoftMcp.Fakes.GraphTransport,
  MicrosoftMcp.Fakes.UpstreamAccounts,
  MicrosoftMcp.Tests.ToolCall;

type
  // The two ways a confirmed tool gets its confirmation: a question to the user of a client that can ask, and the
  // confirmation_token for any other client.
  [TestFixture]
  TToolConfirmationTests = class
  private
    FMailboxes: IMailboxRepository;
    FAccounts: TFakeUpstreamAccounts;
    FAccountsInterface: IInterface;
    FTransport: TFakeGraphTransport;
    FTransportInterface: IInterface;
    FClock: TFakeClock;
    FClockInterface: IInterface;
    FServices: IToolServices;
    FTool: IMCPTool;

    function TokenSummary: string;
    procedure AssertRefused(const AnswerJson, ExpectedAnswer: string);
    procedure AssertAsksAgain(const ArgumentsJson: string; const Question: TToolQuestion; const AnswerJson: string);
    procedure AssertGetsToken(const Era: TMCPProtocolEra; const CapabilitiesJson: string);

  public
    [Setup]
    procedure Setup;

    [TearDown]
    procedure TearDown;

    [Test]
    procedure AskingClientGetsTheSummaryAsQuestion;

    [Test]
    procedure QuestionAsksForOneBooleanField;

    [Test]
    procedure YesRuns;

    [Test]
    procedure NoDoesNothing;

    [Test]
    procedure UncheckedConfirmationDoesNothing;

    [Test]
    procedure CancelDoesNothing;

    [Test]
    [TestCase('accept without the form', '{"action":"accept"}', '|')]
    [TestCase('confirm as text', '{"action":"accept","content":{"confirm":"true"}}', '|')]
    [TestCase('form without confirm', '{"action":"accept","content":{}}', '|')]
    [TestCase('unknown action', '{"action":"approve","content":{"confirm":true}}', '|')]
    [TestCase('no action', '{"content":{"confirm":true}}', '|')]
    procedure AnswerThatCannotBeReadDoesNothing(const AnswerJson: string);

    [Test]
    procedure TokenArgumentDoesNotSkipTheQuestion;

    [Test]
    procedure YesWithoutItsQuestionAsksAgain;

    [Test]
    procedure YesWorksOnce;

    [Test]
    procedure NoUsesUpTheQuestion;

    [Test]
    procedure YesForOtherArgumentsAsksAgain;

    [Test]
    procedure YesOfAnotherUserAsksAgain;

    [Test]
    procedure YesAfterTenMinutesAsksAgain;

    [Test]
    procedure ClientWithFormModeIsAsked;

    [Test]
    procedure ClientWithoutElicitationGetsToken;

    [Test]
    procedure ClientWithOnlyUrlModeGetsToken;

    [Test]
    procedure LegacyClientGetsToken;

    [Test]
    procedure AnswerOfClientThatCannotAskIsIgnored;

    [Test]
    procedure UnknownTokenGetsNewTokenAndDoesNothing;
  end;

  // The question through the JSON-RPC processor of the MCP library, which seals the state into requestState.
  [TestFixture]
  TToolConfirmationProtocolTests = class
  private
    FMailboxes: IMailboxRepository;
    FAccounts: TFakeUpstreamAccounts;
    FAccountsInterface: IInterface;
    FTransport: TFakeGraphTransport;
    FTransportInterface: IInterface;
    FServices: IToolServices;
    FProcessor: TMCPJsonRpcProcessor;

    function CallTool(const ArgumentsJson, ExtraParams: string): TJSONObject;
    function CallToolLegacy(const ArgumentsJson: string): TJSONObject;
    function Process(const Body, Principal: string): TJSONObject;

  public
    [Setup]
    procedure Setup;

    [TearDown]
    procedure TearDown;

    [Test]
    procedure FirstCallReturnsTheQuestionAndRequestState;

    [Test]
    procedure RetryWithYesAndRequestStateRuns;

    [Test]
    procedure RequestStateOfOtherArgumentsIsRefused;

    [Test]
    procedure RequestStateOfAnotherUserIsRefused;

    [Test]
    procedure LegacyRequestGetsToken;
  end;

implementation

uses
  System.SysUtils,
  MCPAuth.Secret.Token,
  MCPAuth.Client.UpstreamAccounts.Interfaces,
  MCPServer.Mrtr,
  MCPServer.RequestContext,
  MCPServer.ManagerRegistry,
  MCPServer.ToolsManager,
  MicrosoftMcp.Mailbox.Types,
  MicrosoftMcp.Mailbox.Store.Memory,
  MicrosoftMcp.Graph.ClientFactory,
  MicrosoftMcp.Confirm.Memory,
  MicrosoftMcp.Tools.Services,
  MicrosoftMcp.Tools.Base.Tests;

const
  Kees = 'user-kees';
  Anna = 'user-anna';
  KeesAccountKey = 'acc-kees';
  AnnaAccountKey = 'acc-anna';
  AccountPage = 'https://auth.example.test/account';
  ToolName = 'test_delete_message';
  DeleteArguments = '{"mailbox":"work","message_id":"AAMk1"}';
  OtherDeleteArguments = '{"mailbox":"work","message_id":"AAMk2"}';
  DeleteWithTokenFormat = '{"mailbox":"work","message_id":"AAMk1","confirmation_token":"%s"}';
  ExpectedSummary = 'Delete message AAMk1 from mailbox work';
  NoRequestState = '{}';
  StartOfClock = 46000.5;
  MinutesPastLifetime = 11;
  FormModeClient = '{"elicitation":{"form":{},"url":{}}}';
  UrlModeClient = '{"elicitation":{"url":{}}}';
  NoElicitationClient = '{"sampling":{}}';
  DeclinedAnswer = 'declined';
  CancelledAnswer = 'cancelled';
  NotUnderstoodAnswer = 'not_understood';
  ModernCallFormat = '{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"%s","arguments":%s%s,' +
                     '"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
                     '"io.modelcontextprotocol/clientCapabilities":{"elicitation":{}}}}}';
  LegacyCallFormat = '{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"%s","arguments":%s,' +
                     '"_meta":{"io.modelcontextprotocol/clientCapabilities":{"elicitation":{}}}}}';
  LegacyVersion = '2025-11-25';
  YesWithStateFormat = ',"inputResponses":{"confirmation":{"action":"accept","content":{"confirm":true}}},"requestState":"%s"';
  InvalidParamsCode = -32602;

type
  TTestMailboxes = class
  public
    class function NewMailbox(const UserId, AccountKey: string): TMailbox; static;
    class function NewAccount(const UserId, AccountKey: string): TRemoteAccount; static;
  end;

{ TTestMailboxes }

class function TTestMailboxes.NewMailbox(const UserId, AccountKey: string): TMailbox;
begin
  Result := Default(TMailbox);
  Result.UserId      := UserId;
  Result.Slug        := 'work';
  Result.DisplayName := 'work';
  Result.AccountKey  := AccountKey;
  Result.Kind        := TMailboxKind.Own;
end;

class function TTestMailboxes.NewAccount(const UserId, AccountKey: string): TRemoteAccount;
begin
  Result := Default(TRemoteAccount);
  Result.Key         := AccountKey;
  Result.UserName    := Format('%s@example.test', [UserId]);
  Result.DisplayName := UserId;
end;

{ TToolConfirmationTests }

procedure TToolConfirmationTests.Setup;
begin
  FMailboxes := TMailboxStoreMemory.Create;

  FAccounts := TFakeUpstreamAccounts.Create;
  FAccountsInterface := FAccounts;

  FTransport := TFakeGraphTransport.Create;
  FTransportInterface := FTransport;

  FClock := TFakeClock.Create(StartOfClock);
  FClockInterface := FClock;

  const Confirmations = TConfirmationsMemory.Create(TTokenGenerator.Create, FClock);
  FServices := TToolServices.Create(FMailboxes, FAccounts, TGraphClientFactory.Create(FTransport), Confirmations, AccountPage);

  FAccounts.AddAccount(Kees, TTestMailboxes.NewAccount(Kees, KeesAccountKey), 'token-kees');
  FAccounts.AddAccount(Anna, TTestMailboxes.NewAccount(Anna, AnnaAccountKey), 'token-anna');
  FMailboxes.Save(TTestMailboxes.NewMailbox(Kees, KeesAccountKey));
  FMailboxes.Save(TTestMailboxes.NewMailbox(Anna, AnnaAccountKey));

  FTransport.Respond(204, '');
  FTool := TDeleteMessageTool.Create(FServices);
end;

procedure TToolConfirmationTests.TearDown;
begin
  FTool := nil;
  FServices := nil;
  FClock := nil;
  FClockInterface := nil;
  FTransport := nil;
  FTransportInterface := nil;
  FAccounts := nil;
  FAccountsInterface := nil;
  FMailboxes := nil;
end;

function TToolConfirmationTests.TokenSummary: string;
begin
  const CallResult = TToolCall.Run(FTool, Kees, DeleteArguments);
  try
    Result := TToolCall.Structured(CallResult).GetValue<string>('summary');
  finally
    CallResult.Free;
  end;
end;

procedure TToolConfirmationTests.AssertRefused(const AnswerJson, ExpectedAnswer: string);
begin
  const Question = TToolCall.Ask(FTool, Kees, DeleteArguments);

  const CallResult = TToolCall.Answer(FTool, Kees, DeleteArguments, Question, AnswerJson);
  try
    Assert.IsFalse(TToolCall.IsError(CallResult), CallResult.ToJSON);

    const Outcome = TToolCall.Structured(CallResult);
    Assert.IsFalse(Outcome.GetValue<Boolean>('carried_out'));
    Assert.AreEqual(ExpectedAnswer, Outcome.GetValue<string>('answer'));
    Assert.Contains(Outcome.GetValue<string>('note'), 'Nothing has been done');
    Assert.AreEqual(0, FTransport.RequestCount, 'An answer other than yes must not reach Graph');
  finally
    CallResult.Free;
  end;
end;

procedure TToolConfirmationTests.AssertAsksAgain(const ArgumentsJson: string; const Question: TToolQuestion; const AnswerJson: string);
begin
  const RequestsBefore = FTransport.RequestCount;

  Assert.WillRaise(
    procedure
    begin
      TToolCall.Answer(FTool, Kees, ArgumentsJson, Question, AnswerJson).Free;
    end,
    EMCPInputRequired);

  Assert.AreEqual(RequestsBefore, FTransport.RequestCount, 'A call that asks again must not reach Graph');
end;

procedure TToolConfirmationTests.AssertGetsToken(const Era: TMCPProtocolEra; const CapabilitiesJson: string);
begin
  const CallResult = TToolCall.Run(FTool, Kees, DeleteArguments, Era, CapabilitiesJson);
  try
    const Answer = TToolCall.Structured(CallResult);
    Assert.IsTrue(Answer.GetValue<Boolean>('confirmation_required'), CallResult.ToJSON);
    Assert.IsFalse(Answer.GetValue<string>('confirmation_token').IsEmpty);
    Assert.AreEqual(0, FTransport.RequestCount);
  finally
    CallResult.Free;
  end;
end;

procedure TToolConfirmationTests.AskingClientGetsTheSummaryAsQuestion;
begin
  const Question = TToolCall.Ask(FTool, Kees, DeleteArguments);

  Assert.AreEqual(ExpectedSummary, Question.Text);
  Assert.AreEqual(TokenSummary, Question.Text, 'The user sees the text a client without questions gets as summary');
  Assert.AreEqual(0, FTransport.RequestCount, 'Asking must not reach Graph');
end;

procedure TToolConfirmationTests.QuestionAsksForOneBooleanField;
begin
  const Question = TToolCall.Ask(FTool, Kees, DeleteArguments);

  const Form = TJSONObject.ParseJSONValue(Question.Form) as TJSONObject;
  try
    Assert.AreEqual('boolean', Form.GetValue<string>('properties.confirm.type'));
    Assert.AreEqual('confirm', Form.GetValue<string>('required[0]'));
    Assert.AreEqual(1, Form.GetValue<TJSONObject>('properties').Count);
  finally
    Form.Free;
  end;
end;

procedure TToolConfirmationTests.YesRuns;
begin
  const Question = TToolCall.Ask(FTool, Kees, DeleteArguments);

  const CallResult = TToolCall.Answer(FTool, Kees, DeleteArguments, Question, TToolCall.Yes);
  try
    Assert.IsFalse(TToolCall.IsError(CallResult), CallResult.ToJSON);
    Assert.AreEqual('AAMk1', TToolCall.Structured(CallResult).GetValue<string>('deleted'));
    Assert.AreEqual(1, FTransport.RequestCount);
    Assert.AreEqual('DELETE', FTransport.LastRequest.Method);
  finally
    CallResult.Free;
  end;
end;

procedure TToolConfirmationTests.NoDoesNothing;
begin
  AssertRefused(TToolCall.No, DeclinedAnswer);
end;

procedure TToolConfirmationTests.UncheckedConfirmationDoesNothing;
begin
  AssertRefused('{"action":"accept","content":{"confirm":false}}', DeclinedAnswer);
end;

procedure TToolConfirmationTests.CancelDoesNothing;
begin
  AssertRefused(TToolCall.Cancel, CancelledAnswer);
end;

procedure TToolConfirmationTests.AnswerThatCannotBeReadDoesNothing(const AnswerJson: string);
begin
  AssertRefused(AnswerJson, NotUnderstoodAnswer);
end;

procedure TToolConfirmationTests.TokenArgumentDoesNotSkipTheQuestion;
begin
  const TokenResult = TToolCall.Run(FTool, Kees, DeleteArguments);
  try
    const Token = TToolCall.Structured(TokenResult).GetValue<string>('confirmation_token');

    const Question = TToolCall.Ask(FTool, Kees, Format(DeleteWithTokenFormat, [Token]));

    Assert.AreEqual(ExpectedSummary, Question.Text);
    Assert.AreEqual(0, FTransport.RequestCount, 'A valid token must not run the tool for a client that asks its user');
  finally
    TokenResult.Free;
  end;
end;

procedure TToolConfirmationTests.YesWithoutItsQuestionAsksAgain;
begin
  var NeverAsked := Default(TToolQuestion);
  NeverAsked.RequestState := NoRequestState;

  AssertAsksAgain(DeleteArguments, NeverAsked, TToolCall.Yes);
end;

procedure TToolConfirmationTests.YesWorksOnce;
begin
  const Question = TToolCall.Ask(FTool, Kees, DeleteArguments);
  TToolCall.Answer(FTool, Kees, DeleteArguments, Question, TToolCall.Yes).Free;

  AssertAsksAgain(DeleteArguments, Question, TToolCall.Yes);

  Assert.AreEqual(1, FTransport.RequestCount, 'The same yes must not delete twice');
end;

procedure TToolConfirmationTests.NoUsesUpTheQuestion;
begin
  const Question = TToolCall.Ask(FTool, Kees, DeleteArguments);
  TToolCall.Answer(FTool, Kees, DeleteArguments, Question, TToolCall.No).Free;

  AssertAsksAgain(DeleteArguments, Question, TToolCall.Yes);
end;

procedure TToolConfirmationTests.YesForOtherArgumentsAsksAgain;
begin
  const Question = TToolCall.Ask(FTool, Kees, DeleteArguments);

  AssertAsksAgain(OtherDeleteArguments, Question, TToolCall.Yes);
end;

procedure TToolConfirmationTests.YesOfAnotherUserAsksAgain;
begin
  const Question = TToolCall.Ask(FTool, Kees, DeleteArguments);

  Assert.WillRaise(
    procedure
    begin
      TToolCall.Answer(FTool, Anna, DeleteArguments, Question, TToolCall.Yes).Free;
    end,
    EMCPInputRequired);

  Assert.AreEqual(0, FTransport.RequestCount);
end;

procedure TToolConfirmationTests.YesAfterTenMinutesAsksAgain;
begin
  const Question = TToolCall.Ask(FTool, Kees, DeleteArguments);
  FClock.AdvanceMinutes(MinutesPastLifetime);

  AssertAsksAgain(DeleteArguments, Question, TToolCall.Yes);
end;

procedure TToolConfirmationTests.ClientWithFormModeIsAsked;
begin
  Assert.WillRaise(
    procedure
    begin
      TToolCall.Run(FTool, Kees, DeleteArguments, TMCPProtocolEra.Modern, FormModeClient).Free;
    end,
    EMCPInputRequired);

  Assert.AreEqual(0, FTransport.RequestCount);
end;

procedure TToolConfirmationTests.ClientWithoutElicitationGetsToken;
begin
  AssertGetsToken(TMCPProtocolEra.Modern, NoElicitationClient);
end;

procedure TToolConfirmationTests.ClientWithOnlyUrlModeGetsToken;
begin
  AssertGetsToken(TMCPProtocolEra.Modern, UrlModeClient);
end;

procedure TToolConfirmationTests.LegacyClientGetsToken;
begin
  AssertGetsToken(TMCPProtocolEra.Legacy, TToolCall.AskingClient);
end;

procedure TToolConfirmationTests.AnswerOfClientThatCannotAskIsIgnored;
begin
  const Question = TToolCall.Ask(FTool, Kees, DeleteArguments);

  const CallResult = TToolCall.Answer(FTool, Kees, DeleteArguments, Question, TToolCall.Yes, NoElicitationClient);
  try
    Assert.IsTrue(TToolCall.Structured(CallResult).GetValue<Boolean>('confirmation_required'), CallResult.ToJSON);
    Assert.AreEqual(0, FTransport.RequestCount, 'A yes from a client that cannot ask its user must not run the tool');
  finally
    CallResult.Free;
  end;
end;

procedure TToolConfirmationTests.UnknownTokenGetsNewTokenAndDoesNothing;
begin
  const CallResult = TToolCall.Run(FTool, Kees, Format(DeleteWithTokenFormat, ['made-up']));
  try
    const Answer = TToolCall.Structured(CallResult);
    Assert.IsTrue(Answer.GetValue<Boolean>('confirmation_required'), CallResult.ToJSON);
    Assert.Contains(Answer.GetValue<string>('note'), 'not valid');
    Assert.AreEqual(0, FTransport.RequestCount);
  finally
    CallResult.Free;
  end;
end;

{ TToolConfirmationProtocolTests }

procedure TToolConfirmationProtocolTests.Setup;
begin
  FMailboxes := TMailboxStoreMemory.Create;

  FAccounts := TFakeUpstreamAccounts.Create;
  FAccountsInterface := FAccounts;

  FTransport := TFakeGraphTransport.Create;
  FTransportInterface := FTransport;

  const Confirmations = TConfirmationsMemory.Create(TTokenGenerator.Create, TFakeClock.Create(StartOfClock));
  FServices := TToolServices.Create(FMailboxes, FAccounts, TGraphClientFactory.Create(FTransport), Confirmations, AccountPage);

  FAccounts.AddAccount(Kees, TTestMailboxes.NewAccount(Kees, KeesAccountKey), 'token-kees');
  FAccounts.AddAccount(Anna, TTestMailboxes.NewAccount(Anna, AnnaAccountKey), 'token-anna');
  FMailboxes.Save(TTestMailboxes.NewMailbox(Kees, KeesAccountKey));
  FMailboxes.Save(TTestMailboxes.NewMailbox(Anna, AnnaAccountKey));

  FTransport.Respond(204, '');

  const Tools = TMCPToolsManager.Create(False);
  Tools.AddTool(TDeleteMessageTool.Create(FServices));

  const Managers = TMCPManagerRegistry.Create;
  Managers.RegisterManager(Tools);

  FProcessor := TMCPJsonRpcProcessor.Create(Managers);
end;

procedure TToolConfirmationProtocolTests.TearDown;
begin
  FProcessor.Free;
  FServices := nil;
  FTransport := nil;
  FTransportInterface := nil;
  FAccounts := nil;
  FAccountsInterface := nil;
  FMailboxes := nil;
end;

function TToolConfirmationProtocolTests.CallTool(const ArgumentsJson, ExtraParams: string): TJSONObject;
begin
  Result := Process(Format(ModernCallFormat, [ToolName, ArgumentsJson, ExtraParams]), Kees);
end;

function TToolConfirmationProtocolTests.CallToolLegacy(const ArgumentsJson: string): TJSONObject;
begin
  Result := Process(Format(LegacyCallFormat, [ToolName, ArgumentsJson]), Kees);
end;

function TToolConfirmationProtocolTests.Process(const Body, Principal: string): TJSONObject;
begin
  var Hints := TMCPTransportHints.None;
  Hints.Principal := Principal;

  const Outcome = FProcessor.ProcessRequestEx(Body, Hints);

  Result := TJSONObject.ParseJSONValue(Outcome.Body) as TJSONObject;
end;

procedure TToolConfirmationProtocolTests.FirstCallReturnsTheQuestionAndRequestState;
begin
  const Response = CallTool(DeleteArguments, '');
  try
    Assert.AreEqual('input_required', Response.GetValue<string>('result.resultType'), Response.ToJSON);
    Assert.AreEqual('elicitation/create', Response.GetValue<string>('result.inputRequests.confirmation.method'));
    Assert.AreEqual(ExpectedSummary, Response.GetValue<string>('result.inputRequests.confirmation.params.message'));
    Assert.IsFalse(Response.GetValue<string>('result.requestState').IsEmpty);
    Assert.AreEqual(0, FTransport.RequestCount);
  finally
    Response.Free;
  end;
end;

procedure TToolConfirmationProtocolTests.RetryWithYesAndRequestStateRuns;
begin
  const Question = CallTool(DeleteArguments, '');
  try
    const RequestState = Question.GetValue<string>('result.requestState');

    const Response = CallTool(DeleteArguments, Format(YesWithStateFormat, [RequestState]));
    try
      Assert.AreEqual('AAMk1', Response.GetValue<string>('result.structuredContent.deleted'), Response.ToJSON);
      Assert.AreEqual(1, FTransport.RequestCount);
    finally
      Response.Free;
    end;
  finally
    Question.Free;
  end;
end;

procedure TToolConfirmationProtocolTests.RequestStateOfOtherArgumentsIsRefused;
begin
  const Question = CallTool(DeleteArguments, '');
  try
    const RequestState = Question.GetValue<string>('result.requestState');

    const Response = CallTool(OtherDeleteArguments, Format(YesWithStateFormat, [RequestState]));
    try
      Assert.AreEqual(InvalidParamsCode, Response.GetValue<Integer>('error.code'), Response.ToJSON);
      Assert.AreEqual(0, FTransport.RequestCount);
    finally
      Response.Free;
    end;
  finally
    Question.Free;
  end;
end;

procedure TToolConfirmationProtocolTests.RequestStateOfAnotherUserIsRefused;
begin
  const Question = CallTool(DeleteArguments, '');
  try
    const RequestState = Question.GetValue<string>('result.requestState');
    const Retry = Format(ModernCallFormat, [ToolName, DeleteArguments, Format(YesWithStateFormat, [RequestState])]);

    const Response = Process(Retry, Anna);
    try
      Assert.AreEqual(InvalidParamsCode, Response.GetValue<Integer>('error.code'), Response.ToJSON);
      Assert.AreEqual(0, FTransport.RequestCount);
    finally
      Response.Free;
    end;
  finally
    Question.Free;
  end;
end;

procedure TToolConfirmationProtocolTests.LegacyRequestGetsToken;
begin
  const Response = CallToolLegacy(DeleteArguments);
  try
    Assert.IsTrue(Response.GetValue<Boolean>('result.structuredContent.confirmation_required'), Response.ToJSON);
    Assert.IsFalse(Response.GetValue<string>('result.structuredContent.confirmation_token').IsEmpty);
    Assert.AreEqual(0, FTransport.RequestCount);
  finally
    Response.Free;
  end;
end;

end.
