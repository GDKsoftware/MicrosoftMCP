unit MicrosoftMcp.Tools.Mail.Tests;

interface

uses
  DUnitX.TestFramework,
  System.JSON,
  MCPServer.Tool.Base,
  MicrosoftMcp.Mailbox.Types,
  MicrosoftMcp.Mailbox.Interfaces,
  MicrosoftMcp.Tools.Services.Interfaces,
  MicrosoftMcp.Fakes.GraphTransport,
  MicrosoftMcp.Fakes.UpstreamAccounts;

type
  [TestFixture]
  TMailToolsTests = class
  private
    FMailboxes: IMailboxRepository;
    FAccounts: TFakeUpstreamAccounts;
    FAccountsInterface: IInterface;
    FTransport: TFakeGraphTransport;
    FTransportInterface: IInterface;
    FServices: IToolServices;

    procedure AddMailbox(const Slug: string; const Kind: TMailboxKind; const Address: string);
    function Call(const Tool: IMCPTool; const ArgumentsJson: string): TJSONObject;
    function Confirm(const Tool: IMCPTool; const ArgumentsJson: string): string;
    function RequestBody(const Index: Integer): TJSONObject;

  public
    [Setup]
    procedure Setup;

    [TearDown]
    procedure TearDown;

    [Test]
    procedure SearchPassesQueryAndTop;

    [Test]
    procedure TopIsCappedAt100;

    [Test]
    procedure SearchEscapesQuotesInQuery;
    [Test]
    procedure SearchEscapesTrailingBackslash;
    [Test]
    procedure SearchEscapesBackslashBeforeQuote;

    [Test]
    procedure ReadReturnsTextBodyByDefault;

    [Test]
    procedure Read_BodyOverTheLimit_IsTruncated;

    [Test]
    procedure GetSignature_SignatureOverTheLimit_IsTruncated;

    [Test]
    procedure Read_OffsetOfEachEarlierAnswer_ReadsTheWholeBody;

    [Test]
    procedure GetSignature_OffsetOfEachEarlierAnswer_ReadsTheWholeSignature;

    [Test]
    procedure Read_OffsetPastTheEnd_IsRefused;

    [Test]
    procedure Read_OffsetInsideACharacter_IsRefused;

    [Test]
    procedure Read_NegativeOffset_IsRefused;

    [Test]
    procedure ReadAndGetSignature_Schemas_DescribeReadingOn;

    [Test]
    procedure Read_OffsetWithMaxLength_ReturnsThatPiece;

    [Test]
    procedure Read_MaxLengthAtTheLowerBound_ReturnsOneByte;

    [Test]
    procedure Read_MaxLengthAtTheUpperBound_ReturnsTheBody;

    [Test]
    [TestCase('Negative', '-1')]
    [TestCase('OneOverTheUpperBound', '1048577')]
    procedure Read_MaxLengthOutOfRange_IsRefused(const MaxLength: Integer);

    [Test]
    procedure Read_MaxLengthOfZero_UsesTheDefaultOfTheServer;

    [Test]
    procedure Read_MaxLengthSmallerThanTheCharacter_ReturnsTheWholeCharacter;

    [Test]
    procedure Read_SmallMaxLength_ReadsTheWholeBody;

    [Test]
    procedure Read_DefaultOfTheServer_SetsThePieceWithoutMaxLength;

    [Test]
    procedure GetSignature_OffsetWithMaxLength_ReturnsThatPiece;

    [Test]
    procedure ListHidesBodies;

    [Test]
    procedure ListFoldersReturnsCounts;

    [Test]
    procedure GetAttachmentReturnsEmbeddedResource;

    [Test]
    procedure AttachmentOver10MbIsRefused;

    [Test]
    procedure CreateDraftSendsRecipients;

    [Test]
    procedure UpdateDraftKeepsOmittedFields;

    [Test]
    procedure ReplyDraftHonoursReplyAll;

    [Test]
    procedure SendWithoutTokenDoesNotCallGraph;

    [Test]
    procedure SendSummaryShowsTheText;

    [Test]
    procedure SendSummaryShortensLongText;

    [Test]
    procedure SendWithTokenCreatesAndSendsDraft;

    [Test]
    procedure SendDraftSummaryNamesRecipients;

    [Test]
    procedure SendDraftSummaryNamesCcAndBcc;

    [Test]
    procedure SendDraftWithTokenSendsUnchangedDraft;

    [Test]
    procedure UpdatedDraftInvalidatesToken;

    [Test]
    procedure DeleteDraftRefusesNonDraft;

    [Test]
    procedure DeleteDraftNeedsConfirmation;

    [Test]
    procedure ForwardSummaryNamesMailboxAndRecipients;

    [Test]
    procedure ForwardSummaryShowsCommentAndAttachments;

    [Test]
    procedure DeleteMovesToDeletedItems;

    [Test]
    procedure MoveAcceptsWellKnownFolderName;

    [Test]
    procedure MoveToDeletedItemsPointsToMailDelete;
    [Test]
    procedure MoveToRecoverableItemsPointsToMailDelete;

    [Test]
    procedure AttachmentMissingFromListIsNotDownloaded;

    [Test]
    procedure MarkReadSendsIsRead;

    [Test]
    procedure SharedMailboxRequestsUseUsersPath;

    [Test]
    procedure ToolsCarryTheirAnnotations;
  end;

implementation

uses
  System.SysUtils,
  MCPAuth.Clock,
  MCPAuth.Secret.Token,
  MCPAuth.Client.UpstreamAccounts.Interfaces,
  MicrosoftMcp.Mailbox.Store.Memory,
  MicrosoftMcp.Graph.ClientFactory,
  MicrosoftMcp.Confirm.Memory,
  MicrosoftMcp.Tools.Services,
  MicrosoftMcp.Tools.Mail.Search,
  MicrosoftMcp.Tools.Mail.List,
  MicrosoftMcp.Tools.Mail.Read,
  MicrosoftMcp.Tools.Mail.ListFolders,
  MicrosoftMcp.Tools.Mail.ListAttachments,
  MicrosoftMcp.Tools.Mail.GetAttachment,
  MicrosoftMcp.Tools.Mail.CreateDraft,
  MicrosoftMcp.Tools.Mail.UpdateDraft,
  MicrosoftMcp.Tools.Mail.CreateReplyDraft,
  MicrosoftMcp.Tools.Mail.CreateForwardDraft,
  MicrosoftMcp.Tools.Mail.DeleteDraft,
  MicrosoftMcp.Tools.Mail.SendDraft,
  MicrosoftMcp.Tools.Mail.Send,
  MicrosoftMcp.Tools.Mail.Forward,
  MicrosoftMcp.Tools.Mail.Move,
  MicrosoftMcp.Tools.Mail.MarkRead,
  MicrosoftMcp.Tools.Mail.Delete,
  MicrosoftMcp.Tools.Mail.GetSignature,
  MicrosoftMcp.Tools.LimitedText,
  MicrosoftMcp.Tests.LimitedText,
  MicrosoftMcp.Tests.ToolCall;

const
  Kees = 'user-kees';
  WorkKey = 'acc-work';
  WorkUpn = 'kees@gdk.example.test';
  OwnSlug = 'gdk';
  SharedSlug = 'sales';
  SharedAddress = 'sales@gdk.example.test';
  EmptyList = '{"value":[]}';
  SignatureNone = '{"signatureHtml":""}';
  BodyText = 'SECRET BODY TEXT';
  MessageJson = '{"id":"m1","subject":"Quarterly numbers","from":{"emailAddress":{"name":"Anna","address":"anna@other.example.test"}},' +
                '"toRecipients":[{"emailAddress":{"name":"Kees","address":"kees@gdk.example.test"}}],' +
                '"receivedDateTime":"2026-11-01T09:00:00Z","isRead":false,"hasAttachments":true,"bodyPreview":"Hello Kees",' +
                '"body":{"contentType":"text","content":"' + BodyText + '"}}';
  DraftFormat = '{"id":"d1","subject":"Offer","isDraft":true,"changeKey":"%s","lastModifiedDateTime":"2026-11-02T10:00:00Z",' +
                '"toRecipients":[{"emailAddress":{"name":"Anna","address":"anna@other.example.test"}}],' +
                '"ccRecipients":[{"emailAddress":{"address":"cc@other.example.test"}}],' +
                '"bccRecipients":[{"emailAddress":{"address":"hidden@outside.example.test"}}]}';
  SendDraftArguments = '{"mailbox":"gdk","draft_id":"d1"}';
  ReadFromOffsetFormat = '{"mailbox":"gdk","message_id":"m1","offset":%d}';
  ReadWithMaxLengthFormat = '{"mailbox":"gdk","message_id":"m1","max_length":%d}';
  AccountPage = 'https://auth.example.test/account';
  BodyMember = 'body';
  NextOffsetMember = 'next_offset';
  SignatureFormat = '{"signatureHtml":"%s"}';
  // U+20AC, three bytes in UTF-8.
  EuroSign = #$20AC;

{ TMailToolsTests }

procedure TMailToolsTests.Setup;
begin
  FMailboxes := TMailboxStoreMemory.Create;

  FAccounts := TFakeUpstreamAccounts.Create;
  FAccountsInterface := FAccounts;

  FTransport := TFakeGraphTransport.Create;
  FTransportInterface := FTransport;

  const Confirmations = TConfirmationsMemory.Create(TTokenGenerator.Create, TSystemClock.Create);
  FServices := TToolServices.Create(FMailboxes, FAccounts, TGraphClientFactory.Create(FTransport), Confirmations, AccountPage);

  var Account := Default(TRemoteAccount);
  Account.Key         := WorkKey;
  Account.Provider    := 'microsoft';
  Account.UserName    := WorkUpn;
  Account.DisplayName := 'Kees (GDK)';
  FAccounts.AddAccount(Kees, Account, 'token-work');

  AddMailbox(OwnSlug, TMailboxKind.Own, '');
  AddMailbox(SharedSlug, TMailboxKind.Shared, SharedAddress);
end;

procedure TMailToolsTests.TearDown;
begin
  FServices := nil;
  FTransport := nil;
  FTransportInterface := nil;
  FAccounts := nil;
  FAccountsInterface := nil;
  FMailboxes := nil;
end;

procedure TMailToolsTests.AddMailbox(const Slug: string; const Kind: TMailboxKind; const Address: string);
begin
  var Mailbox := Default(TMailbox);
  Mailbox.UserId      := Kees;
  Mailbox.Slug        := Slug;
  Mailbox.DisplayName := Slug;
  Mailbox.Address     := Address;
  Mailbox.AccountKey  := WorkKey;
  Mailbox.Kind        := Kind;

  FMailboxes.Save(Mailbox);
end;

function TMailToolsTests.Call(const Tool: IMCPTool; const ArgumentsJson: string): TJSONObject;
begin
  Result := TToolCall.Run(Tool, Kees, ArgumentsJson);
end;

// Calls a confirmed tool twice, as Claude does, and returns the answer of the second call.
function TMailToolsTests.Confirm(const Tool: IMCPTool; const ArgumentsJson: string): string;
begin
  const FirstAnswer = Call(Tool, ArgumentsJson);
  try
    const Token = TToolCall.Structured(FirstAnswer).GetValue<string>('confirmation_token');
    const WithToken = ArgumentsJson.TrimRight(['}']) + Format(',"confirmation_token":"%s"}', [Token]);

    const SecondAnswer = Call(Tool, WithToken);
    try
      Assert.IsFalse(TToolCall.IsError(SecondAnswer), SecondAnswer.ToJSON);
      Result := SecondAnswer.ToJSON;
    finally
      SecondAnswer.Free;
    end;
  finally
    FirstAnswer.Free;
  end;
end;

function TMailToolsTests.RequestBody(const Index: Integer): TJSONObject;
begin
  Result := TJSONObject.ParseJSONValue(FTransport.RequestAt(Index).Body) as TJSONObject;
end;

procedure TMailToolsTests.SearchPassesQueryAndTop;
begin
  FTransport.Respond(200, '{"value":[' + MessageJson + ']}');
  const Tool: IMCPTool = TMailSearchTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","query":"quarterly","top":10}');
  try
    Assert.IsFalse(TToolCall.IsError(CallResult), CallResult.ToJSON);

    const Request = FTransport.LastRequest;
    Assert.AreEqual('GET', Request.Method);
    Assert.Contains(Request.Url, '/me/messages');
    Assert.Contains(Request.Url, 'quarterly');
    Assert.Contains(Request.Url, 'top=10');
    Assert.AreEqual('Quarterly numbers', TToolCall.Structured(CallResult).GetValue<string>('messages[0].subject'));
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.TopIsCappedAt100;
begin
  FTransport.Respond(200, EmptyList);
  const Tool: IMCPTool = TMailListTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","top":500}');
  try
    Assert.IsFalse(TToolCall.IsError(CallResult), CallResult.ToJSON);
    Assert.Contains(FTransport.LastRequest.Url, 'top=100');
    Assert.IsFalse(FTransport.LastRequest.Url.Contains('top=500'));
    Assert.Contains(FTransport.LastRequest.Url, '/me/mailFolders/inbox/messages');
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.ReadReturnsTextBodyByDefault;
begin
  FTransport.Respond(200, MessageJson);
  const Tool: IMCPTool = TMailReadTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","message_id":"m1"}');
  try
    Assert.IsFalse(TToolCall.IsError(CallResult), CallResult.ToJSON);

    var AskedForText := False;
    for var Header in FTransport.LastRequest.Headers do
    begin
      AskedForText := AskedForText or Header.Value.Contains('body-content-type="text"');
    end;
    Assert.IsTrue(AskedForText, 'The request must ask Graph for a text body');

    const Answer = TToolCall.Structured(CallResult);
    Assert.AreEqual(BodyText, Answer.GetValue<string>('body'));
    Assert.AreEqual('text', Answer.GetValue<string>('body_format'));
    Assert.AreEqual('Anna <anna@other.example.test>', Answer.GetValue<string>('from'));
    TLimitedTextCheck.AssertComplete(Answer, BodyText.Length);
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.Read_BodyOverTheLimit_IsTruncated;
begin
  const LongBody = TLimitedTextCheck.CreateTextOverTheLimit;
  const LongMessageJson = MessageJson.Replace(BodyText, LongBody);
  FTransport.Respond(200, LongMessageJson);
  const Tool: IMCPTool = TMailReadTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","message_id":"m1","body_format":"html"}');
  try
    const Answer = TToolCall.Structured(CallResult);

    TLimitedTextCheck.AssertTruncated(Answer, 'body');
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.GetSignature_SignatureOverTheLimit_IsTruncated;
begin
  const LongSignature = TLimitedTextCheck.CreateTextOverTheLimit;
  const SignatureJson = Format(SignatureFormat, [LongSignature]);
  FTransport.Respond(200, SignatureJson);
  const Tool: IMCPTool = TMailGetSignatureTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk"}');
  try
    const Answer = TToolCall.Structured(CallResult);

    TLimitedTextCheck.AssertTruncated(Answer, 'signature_html');
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.Read_OffsetOfEachEarlierAnswer_ReadsTheWholeBody;
begin
  const LongBody = TLimitedTextCheck.CreatePairsOverTheLimit;
  const LongMessageJson = MessageJson.Replace(BodyText, LongBody);
  FTransport.Respond(200, LongMessageJson);
  FTransport.Respond(200, LongMessageJson);
  const Tool: IMCPTool = TMailReadTool.Create(FServices);

  TLimitedTextCheck.AssertPiecesAreTheText(Tool, Kees, ReadFromOffsetFormat, 'structuredContent.body', LongBody);
end;

procedure TMailToolsTests.GetSignature_OffsetOfEachEarlierAnswer_ReadsTheWholeSignature;
begin
  const LongSignature = TLimitedTextCheck.CreatePairsOverTheLimit;
  const SignatureJson = Format(SignatureFormat, [LongSignature]);
  FTransport.Respond(200, SignatureJson);
  FTransport.Respond(200, SignatureJson);
  const Tool: IMCPTool = TMailGetSignatureTool.Create(FServices);

  TLimitedTextCheck.AssertPiecesAreTheText(Tool, Kees, '{"mailbox":"gdk","offset":%d}', 'structuredContent.signature_html', LongSignature);
end;

procedure TMailToolsTests.Read_OffsetPastTheEnd_IsRefused;
begin
  FTransport.Respond(200, MessageJson);
  const Tool: IMCPTool = TMailReadTool.Create(FServices);
  const ArgumentsJson = Format(ReadFromOffsetFormat, [BodyText.Length + 1]);

  const CallResult = Call(Tool, ArgumentsJson);
  try
    TLimitedTextCheck.AssertRefused(CallResult, 'past the end');
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.Read_OffsetInsideACharacter_IsRefused;
begin
  const EuroBody = EuroSign + ' 100';
  const EuroMessageJson = MessageJson.Replace(BodyText, EuroBody);
  FTransport.Respond(200, EuroMessageJson);
  const Tool: IMCPTool = TMailReadTool.Create(FServices);
  const ArgumentsJson = Format(ReadFromOffsetFormat, [1]);

  const CallResult = Call(Tool, ArgumentsJson);
  try
    TLimitedTextCheck.AssertRefused(CallResult, 'start of a character');
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.Read_NegativeOffset_IsRefused;
begin
  FTransport.Respond(200, MessageJson);
  const Tool: IMCPTool = TMailReadTool.Create(FServices);
  const ArgumentsJson = Format(ReadFromOffsetFormat, [-1]);

  const CallResult = Call(Tool, ArgumentsJson);
  try
    TLimitedTextCheck.AssertRefused(CallResult, '0 or higher');
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.ReadAndGetSignature_Schemas_DescribeReadingOn;
begin
  const ReadTool: IMCPTool = TMailReadTool.Create(FServices);
  const SignatureTool: IMCPTool = TMailGetSignatureTool.Create(FServices);

  TLimitedTextCheck.AssertSchemasDescribeReadingOn(ReadTool);
  TLimitedTextCheck.AssertSchemasDescribeReadingOn(SignatureTool);
end;

procedure TMailToolsTests.Read_OffsetWithMaxLength_ReturnsThatPiece;
begin
  FTransport.Respond(200, MessageJson);
  const Tool: IMCPTool = TMailReadTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","message_id":"m1","offset":7,"max_length":4}');
  try
    const Answer = TToolCall.Structured(CallResult);
    const Body = Answer.GetValue<string>(BodyMember);
    const IsTruncated = Answer.GetValue<Boolean>(TLimitedTextCheck.TruncatedMember);
    const NextOffset = Answer.GetValue<Int64>(NextOffsetMember);
    const FullSize = Answer.GetValue<Int64>('full_size');

    Assert.AreEqual('BODY', Body);
    Assert.IsTrue(IsTruncated);
    Assert.AreEqual<Int64>(11, NextOffset);
    Assert.AreEqual<Int64>(BodyText.Length, FullSize);
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.Read_MaxLengthAtTheLowerBound_ReturnsOneByte;
begin
  FTransport.Respond(200, MessageJson);
  const Tool: IMCPTool = TMailReadTool.Create(FServices);
  const ArgumentsJson = Format(ReadWithMaxLengthFormat, [TLimitedText.MinimumLength]);

  const CallResult = Call(Tool, ArgumentsJson);
  try
    const Answer = TToolCall.Structured(CallResult);
    const Body = Answer.GetValue<string>(BodyMember);
    const IsTruncated = Answer.GetValue<Boolean>(TLimitedTextCheck.TruncatedMember);

    Assert.AreEqual('S', Body);
    Assert.IsTrue(IsTruncated);
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.Read_MaxLengthAtTheUpperBound_ReturnsTheBody;
begin
  const LongBody = TLimitedTextCheck.CreateTextOverTheLimit;
  const LongMessageJson = MessageJson.Replace(BodyText, LongBody);
  FTransport.Respond(200, LongMessageJson);
  const Tool: IMCPTool = TMailReadTool.Create(FServices);
  const ArgumentsJson = Format(ReadWithMaxLengthFormat, [TLimitedText.MaximumBytes]);

  const CallResult = Call(Tool, ArgumentsJson);
  try
    const Answer = TToolCall.Structured(CallResult);
    const Body = Answer.GetValue<string>(BodyMember);

    Assert.AreEqual(LongBody.Length, Body.Length);
    TLimitedTextCheck.AssertComplete(Answer, LongBody.Length);
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.Read_MaxLengthOutOfRange_IsRefused(const MaxLength: Integer);
begin
  FTransport.Respond(200, MessageJson);
  const Tool: IMCPTool = TMailReadTool.Create(FServices);
  const ArgumentsJson = Format(ReadWithMaxLengthFormat, [MaxLength]);

  const CallResult = Call(Tool, ArgumentsJson);
  try
    TLimitedTextCheck.AssertRefused(CallResult, 'from 1 to 1048576');
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.Read_MaxLengthOfZero_UsesTheDefaultOfTheServer;
begin
  const LongBody = TLimitedTextCheck.CreateTextOverTheLimit;
  const LongMessageJson = MessageJson.Replace(BodyText, LongBody);
  FTransport.Respond(200, LongMessageJson);
  const Tool: IMCPTool = TMailReadTool.Create(FServices);
  const ArgumentsJson = Format(ReadWithMaxLengthFormat, [0]);

  const CallResult = Call(Tool, ArgumentsJson);
  try
    const Answer = TToolCall.Structured(CallResult);

    TLimitedTextCheck.AssertTruncated(Answer, BodyMember);
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.Read_MaxLengthSmallerThanTheCharacter_ReturnsTheWholeCharacter;
begin
  const EuroBody = EuroSign + ' 100';
  const EuroMessageJson = MessageJson.Replace(BodyText, EuroBody);
  FTransport.Respond(200, EuroMessageJson);
  const Tool: IMCPTool = TMailReadTool.Create(FServices);
  const ArgumentsJson = Format(ReadWithMaxLengthFormat, [1]);

  const CallResult = Call(Tool, ArgumentsJson);
  try
    const Answer = TToolCall.Structured(CallResult);
    const Body = Answer.GetValue<string>(BodyMember);
    const NextOffset = Answer.GetValue<Int64>(NextOffsetMember);

    Assert.AreEqual(EuroSign, Body);
    Assert.AreEqual<Int64>(3, NextOffset);
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.Read_SmallMaxLength_ReadsTheWholeBody;
begin
  const EuroBody = 'Fee ' + EuroSign + ' 100, ' + EuroSign + EuroSign + ' a day';
  const EuroMessageJson = MessageJson.Replace(BodyText, EuroBody);
  const BodySize = TEncoding.UTF8.GetByteCount(EuroBody);

  // A piece of two bytes or of one euro sign: never more calls than the body has bytes.
  for var Index := 1 to BodySize do
  begin
    FTransport.Respond(200, EuroMessageJson);
  end;
  const Tool: IMCPTool = TMailReadTool.Create(FServices);

  TLimitedTextCheck.AssertPiecesAreTheText(Tool, Kees, '{"mailbox":"gdk","message_id":"m1","offset":%d,"max_length":2}', 'structuredContent.body', EuroBody);
end;

procedure TMailToolsTests.Read_DefaultOfTheServer_SetsThePieceWithoutMaxLength;
begin
  const ServerDefault = 6;
  const Confirmations = TConfirmationsMemory.Create(TTokenGenerator.Create, TSystemClock.Create);
  const GraphClients = TGraphClientFactory.Create(FTransport);
  const Services: IToolServices = TToolServices.Create(FMailboxes, FAccounts, GraphClients, Confirmations, AccountPage, ServerDefault);
  FTransport.Respond(200, MessageJson);
  const Tool: IMCPTool = TMailReadTool.Create(Services);

  const CallResult = Call(Tool, '{"mailbox":"gdk","message_id":"m1"}');
  try
    const Answer = TToolCall.Structured(CallResult);
    const Body = Answer.GetValue<string>(BodyMember);
    const NextOffset = Answer.GetValue<Int64>(NextOffsetMember);

    Assert.AreEqual('SECRET', Body);
    Assert.AreEqual<Int64>(ServerDefault, NextOffset);
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.GetSignature_OffsetWithMaxLength_ReturnsThatPiece;
begin
  const SignatureJson = Format(SignatureFormat, ['Kind regards, Kees']);
  FTransport.Respond(200, SignatureJson);
  const Tool: IMCPTool = TMailGetSignatureTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","offset":5,"max_length":7}');
  try
    const Answer = TToolCall.Structured(CallResult);
    const Signature = Answer.GetValue<string>('signature_html');
    const NextOffset = Answer.GetValue<Int64>(NextOffsetMember);

    Assert.AreEqual('regards', Signature);
    Assert.AreEqual<Int64>(12, NextOffset);
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.ListHidesBodies;
begin
  FTransport.Respond(200, '{"value":[' + MessageJson + ']}');
  const Tool: IMCPTool = TMailListTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk"}');
  try
    const Item = TToolCall.Structured(CallResult).GetValue<TJSONObject>('messages[0]');

    Assert.IsFalse(CallResult.ToJSON.Contains(BodyText), 'A list must not carry bodies');
    Assert.IsNull(Item.GetValue('body'));
    Assert.AreEqual('Hello Kees', Item.GetValue<string>('preview'));
    Assert.AreEqual('m1', Item.GetValue<string>('id'));
    Assert.IsTrue(Item.GetValue<Boolean>('has_attachments'));
    Assert.IsFalse(Item.GetValue<Boolean>('is_read'));
    Assert.AreEqual('2026-11-01T09:00:00Z', Item.GetValue<string>('received'));
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.ListFoldersReturnsCounts;
begin
  FTransport.Respond(200, '{"value":[{"id":"f1","displayName":"Inbox","childFolderCount":2,"totalItemCount":40,"unreadItemCount":3}]}');
  const Tool: IMCPTool = TMailListFoldersTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk"}');
  try
    const Folder = TToolCall.Structured(CallResult).GetValue<TJSONObject>('folders[0]');
    Assert.AreEqual('Inbox', Folder.GetValue<string>('display_name'));
    Assert.AreEqual(3, Folder.GetValue<Integer>('unread_item_count'));
    Assert.Contains(FTransport.LastRequest.Url, '/me/mailFolders');
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.GetAttachmentReturnsEmbeddedResource;
begin
  FTransport.Respond(200, '{"value":[{"id":"a1","name":"note.txt","contentType":"text/plain","size":5}]}');
  FTransport.Respond(200, '{"@odata.type":"#microsoft.graph.fileAttachment","id":"a1","name":"note.txt","contentType":"text/plain",' +
                          '"size":5,"contentBytes":"SGVsbG8="}');
  const Tool: IMCPTool = TMailGetAttachmentTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","message_id":"m1","attachment_id":"a1"}');
  try
    Assert.IsFalse(TToolCall.IsError(CallResult), CallResult.ToJSON);

    const Resource = CallResult.GetValue<TJSONObject>('content[1].resource');
    Assert.AreEqual('SGVsbG8=', Resource.GetValue<string>('blob'));
    Assert.AreEqual('text/plain', Resource.GetValue<string>('mimeType'));
    Assert.AreEqual('note.txt', TToolCall.Structured(CallResult).GetValue<string>('name'));
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.AttachmentOver10MbIsRefused;
begin
  FTransport.Respond(200, '{"value":[{"id":"a1","name":"video.mp4","contentType":"video/mp4","size":11000000}]}');
  const Tool: IMCPTool = TMailGetAttachmentTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","message_id":"m1","attachment_id":"a1"}');
  try
    Assert.IsTrue(TToolCall.IsError(CallResult));
    Assert.Contains(TToolCall.Text(CallResult), '10 MB');
    Assert.AreEqual(1, FTransport.RequestCount, 'The content must not be downloaded');
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.CreateDraftSendsRecipients;
begin
  FTransport.Respond(200, SignatureNone);
  FTransport.Respond(201, '{"id":"d1","subject":"Offer"}');
  const Tool: IMCPTool = TMailCreateDraftTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","to":["a@x.example.test"," b@x.example.test"],"cc":["c@x.example.test"],' +
                                '"subject":"Offer","body":"Dear Anna"}');
  try
    Assert.IsFalse(TToolCall.IsError(CallResult), CallResult.ToJSON);
    Assert.AreEqual('d1', TToolCall.Structured(CallResult).GetValue<string>('draft_id'));

    Assert.AreEqual('POST', FTransport.LastRequest.Method);
    Assert.Contains(FTransport.LastRequest.Url, '/me/messages');

    const Body = RequestBody(1);
    try
      Assert.AreEqual('Offer', Body.GetValue<string>('subject'));
      Assert.AreEqual(2, Body.GetValue<TJSONArray>('toRecipients').Count);
      Assert.AreEqual('b@x.example.test', Body.GetValue<string>('toRecipients[1].emailAddress.address'));
      Assert.AreEqual('c@x.example.test', Body.GetValue<string>('ccRecipients[0].emailAddress.address'));
    finally
      Body.Free;
    end;
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.UpdateDraftKeepsOmittedFields;
begin
  FTransport.Respond(200, '{"id":"d1","subject":"Old subject","toRecipients":[{"emailAddress":{"address":"a@x.example.test"}}],' +
                          '"body":{"contentType":"html","content":"<p>old</p>"}}');
  FTransport.Respond(200, '{"id":"d1","subject":"New subject"}');
  const Tool: IMCPTool = TMailUpdateDraftTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","draft_id":"d1","subject":"New subject"}');
  try
    Assert.IsFalse(TToolCall.IsError(CallResult), CallResult.ToJSON);
    Assert.AreEqual('PATCH', FTransport.LastRequest.Method);

    const Body = RequestBody(1);
    try
      Assert.AreEqual('New subject', Body.GetValue<string>('subject'));
      Assert.AreEqual('a@x.example.test', Body.GetValue<string>('toRecipients[0].emailAddress.address'));
      Assert.AreEqual('<p>old</p>', Body.GetValue<string>('body.content'));
    finally
      Body.Free;
    end;
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.ReplyDraftHonoursReplyAll;
begin
  FTransport.Respond(200, MessageJson);
  FTransport.Respond(201, '{"id":"r1","subject":"RE: Quarterly numbers"}');
  const Tool: IMCPTool = TMailCreateReplyDraftTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","message_id":"m1","body":"Thanks","reply_all":true}');
  try
    Assert.IsFalse(TToolCall.IsError(CallResult), CallResult.ToJSON);
    Assert.Contains(FTransport.RequestAt(1).Url, '/createReplyAll');
    Assert.AreEqual('r1', TToolCall.Structured(CallResult).GetValue<string>('draft_id'));
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.SendWithoutTokenDoesNotCallGraph;
begin
  FTransport.Respond(200, SignatureNone);
  const Tool: IMCPTool = TMailSendTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","to":["a@x.example.test"],"subject":"Offer","body":"Dear Anna"}');
  try
    const Answer = TToolCall.Structured(CallResult);
    Assert.IsTrue(Answer.GetValue<Boolean>('confirmation_required'));
    Assert.IsNotEmpty(Answer.GetValue<string>('confirmation_token'));
    Assert.Contains(Answer.GetValue<string>('summary'), 'a@x.example.test');
    Assert.Contains(Answer.GetValue<string>('summary'), 'Offer');
    Assert.AreEqual(0, FTransport.RequestCount);
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.SendSummaryShowsTheText;
begin
  const Tool: IMCPTool = TMailSendTool.Create(FServices);

  const WithText = Call(Tool, '{"mailbox":"gdk","to":["a@x.example.test"],"subject":"Offer","body":"Dear Anna"}');
  const WithoutText = Call(Tool, '{"mailbox":"gdk","to":["a@x.example.test"],"subject":"Offer","body":""}');
  try
    Assert.Contains(TToolCall.Structured(WithText).GetValue<string>('summary'), 'Its text: "Dear Anna".');
    Assert.Contains(TToolCall.Structured(WithoutText).GetValue<string>('summary'), 'Its text: (empty).');
  finally
    WithoutText.Free;
    WithText.Free;
  end;
end;

procedure TMailToolsTests.SendSummaryShortensLongText;
begin
  const Tool: IMCPTool = TMailSendTool.Create(FServices);
  const LongestWhole = StringOfChar('a', 300);
  const LongText = StringOfChar('a', 300) + StringOfChar('b', 700);

  const WholeResult = Call(Tool, Format('{"mailbox":"gdk","to":["a@x.example.test"],"subject":"Offer","body":"%s"}', [LongestWhole]));
  const ShortenedResult = Call(Tool, Format('{"mailbox":"gdk","to":["a@x.example.test"],"subject":"Offer","body":"%s"}', [LongText]));
  try
    Assert.Contains(TToolCall.Structured(WholeResult).GetValue<string>('summary'), Format('"%s".', [LongestWhole]));

    const Summary = TToolCall.Structured(ShortenedResult).GetValue<string>('summary');
    Assert.Contains(Summary, Format('"%s..." (the first 300 of 1000 characters)', [LongestWhole]));
    Assert.DoesNotContain(Summary, 'bbb');
  finally
    ShortenedResult.Free;
    WholeResult.Free;
  end;
end;

procedure TMailToolsTests.SendWithTokenCreatesAndSendsDraft;
begin
  FTransport.Respond(200, SignatureNone);
  FTransport.Respond(201, '{"id":"d9","subject":"Offer"}');
  FTransport.Respond(202, '');
  const Tool: IMCPTool = TMailSendTool.Create(FServices);

  const Answer = Confirm(Tool, '{"mailbox":"gdk","to":["a@x.example.test"],"subject":"Offer","body":"Dear Anna"}');

  Assert.Contains(Answer, 'sent');
  Assert.AreEqual(3, FTransport.RequestCount);
  Assert.AreEqual('POST', FTransport.RequestAt(1).Method);
  Assert.Contains(FTransport.RequestAt(1).Url, '/me/messages');
  Assert.AreEqual('POST', FTransport.RequestAt(2).Method);
  Assert.Contains(FTransport.RequestAt(2).Url, '/messages/d9/send');
end;

procedure TMailToolsTests.SendDraftSummaryNamesRecipients;
begin
  FTransport.Respond(200, MessageJson);
  const Tool: IMCPTool = TMailSendDraftTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","draft_id":"m1"}');
  try
    const Summary = TToolCall.Structured(CallResult).GetValue<string>('summary');
    Assert.Contains(Summary, 'kees@gdk.example.test');
    Assert.Contains(Summary, 'Quarterly numbers');
    for var Index := 0 to FTransport.RequestCount - 1 do
    begin
      Assert.AreEqual('GET', FTransport.RequestAt(Index).Method, 'Only the draft is read; nothing is sent');
    end;
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.SendDraftSummaryNamesCcAndBcc;
begin
  FTransport.Respond(200, Format(DraftFormat, ['ck1']));
  const Tool: IMCPTool = TMailSendDraftTool.Create(FServices);

  const CallResult = Call(Tool, SendDraftArguments);
  try
    const Summary = TToolCall.Structured(CallResult).GetValue<string>('summary');
    Assert.Contains(Summary, 'anna@other.example.test');
    Assert.Contains(Summary, 'cc@other.example.test');
    Assert.Contains(Summary, 'hidden@outside.example.test');
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.SendDraftWithTokenSendsUnchangedDraft;
begin
  FTransport.Respond(200, Format(DraftFormat, ['ck1']));
  FTransport.Respond(200, Format(DraftFormat, ['ck1']));
  FTransport.Respond(200, Format(DraftFormat, ['ck1']));
  FTransport.Respond(202, '');
  const Tool: IMCPTool = TMailSendDraftTool.Create(FServices);

  const Answer = Confirm(Tool, SendDraftArguments);

  Assert.Contains(Answer, 'sent');
  Assert.AreEqual('POST', FTransport.LastRequest.Method);
  Assert.Contains(FTransport.LastRequest.Url, '/messages/d1/send');
end;

procedure TMailToolsTests.UpdatedDraftInvalidatesToken;
begin
  FTransport.Respond(200, Format(DraftFormat, ['ck1']));
  FTransport.Respond(200, Format(DraftFormat, ['ck1']));
  FTransport.Respond(200, Format(DraftFormat, ['ck2']));
  const Tool: IMCPTool = TMailSendDraftTool.Create(FServices);

  const FirstAnswer = Call(Tool, SendDraftArguments);
  try
    const Token = TToolCall.Structured(FirstAnswer).GetValue<string>('confirmation_token');

    const SecondAnswer = Call(Tool, Format('{"mailbox":"gdk","draft_id":"d1","confirmation_token":"%s"}', [Token]));
    try
      Assert.IsTrue(TToolCall.Structured(SecondAnswer).GetValue<Boolean>('confirmation_required'), SecondAnswer.ToJSON);
      for var Index := 0 to FTransport.RequestCount - 1 do
      begin
        Assert.AreEqual('GET', FTransport.RequestAt(Index).Method, 'A draft that changed after the summary must not be sent');
      end;
    finally
      SecondAnswer.Free;
    end;
  finally
    FirstAnswer.Free;
  end;
end;

procedure TMailToolsTests.DeleteDraftRefusesNonDraft;
begin
  FTransport.Respond(200, '{"id":"m1","isDraft":false}');
  FTransport.Respond(204, '');
  const Tool: IMCPTool = TMailDeleteDraftTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","draft_id":"m1"}');
  try
    Assert.IsTrue(TToolCall.IsError(CallResult), CallResult.ToJSON);
    Assert.Contains(TToolCall.Text(CallResult), 'mail_delete');
    Assert.AreEqual(1, FTransport.RequestCount, 'A message that is not a draft must not be deleted');
    Assert.AreEqual('GET', FTransport.LastRequest.Method);
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.DeleteDraftNeedsConfirmation;
begin
  FTransport.Respond(200, Format(DraftFormat, ['ck1']));
  FTransport.Respond(200, Format(DraftFormat, ['ck1']));
  FTransport.Respond(200, Format(DraftFormat, ['ck1']));
  FTransport.Respond(204, '');
  const Tool: IMCPTool = TMailDeleteDraftTool.Create(FServices);
  const Arguments = '{"mailbox":"gdk","draft_id":"d1"}';

  const FirstAnswer = Call(Tool, Arguments);
  try
    Assert.IsTrue(TToolCall.Structured(FirstAnswer).GetValue<Boolean>('confirmation_required'), FirstAnswer.ToJSON);

    const Summary = TToolCall.Structured(FirstAnswer).GetValue<string>('summary');
    Assert.Contains(Summary, 'Delete the draft with subject "Offer"');
    Assert.Contains(Summary, 'anna@other.example.test');
    Assert.Contains(Summary, 'hidden@outside.example.test');
    Assert.Contains(Summary, 'permanently');
    Assert.AreEqual(1, FTransport.RequestCount, 'Nothing is deleted before the confirmation');
    Assert.AreEqual('GET', FTransport.LastRequest.Method);
  finally
    FirstAnswer.Free;
  end;

  const Deleted = TToolCall.Confirm(Tool, Kees, Arguments);
  try
    Assert.IsFalse(TToolCall.IsError(Deleted), Deleted.ToJSON);
    Assert.AreEqual('DELETE', FTransport.LastRequest.Method);
    Assert.Contains(FTransport.LastRequest.Url, '/messages/d1');
  finally
    Deleted.Free;
  end;
end;

procedure TMailToolsTests.ForwardSummaryNamesMailboxAndRecipients;
begin
  FTransport.Respond(200, MessageJson);
  const Tool: IMCPTool = TMailForwardTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","message_id":"m1","to":["boss@x.example.test"],"comment":"FYI"}');
  try
    const Summary = TToolCall.Structured(CallResult).GetValue<string>('summary');
    Assert.Contains(Summary, '"gdk"');
    Assert.Contains(Summary, WorkUpn);
    Assert.Contains(Summary, 'boss@x.example.test');
    Assert.Contains(Summary, 'Quarterly numbers');
    Assert.AreEqual(1, FTransport.RequestCount, 'Nothing is forwarded before the confirmation');
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.ForwardSummaryShowsCommentAndAttachments;
begin
  FTransport.Respond(200, MessageJson);
  FTransport.Respond(200, MessageJson.Replace('"hasAttachments":true', '"hasAttachments":false'));
  const Tool: IMCPTool = TMailForwardTool.Create(FServices);

  const WithBoth = Call(Tool, '{"mailbox":"gdk","message_id":"m1","to":["boss@x.example.test"],"comment":"FYI"}');
  const WithNeither = Call(Tool, '{"mailbox":"gdk","message_id":"m1","to":["boss@x.example.test"]}');
  try
    const SummaryWithBoth = TToolCall.Structured(WithBoth).GetValue<string>('summary');
    Assert.Contains(SummaryWithBoth, 'to boss@x.example.test with the comment "FYI".');
    Assert.Contains(SummaryWithBoth, 'attachments of the message go along');

    const SummaryWithNeither = TToolCall.Structured(WithNeither).GetValue<string>('summary');
    Assert.EndsWith('to boss@x.example.test.', SummaryWithNeither);
  finally
    WithNeither.Free;
    WithBoth.Free;
  end;
end;

procedure TMailToolsTests.DeleteMovesToDeletedItems;
begin
  FTransport.Respond(200, MessageJson);
  FTransport.Respond(201, '{"id":"m1-moved"}');
  const Tool: IMCPTool = TMailDeleteTool.Create(FServices);

  const FirstAnswer = Call(Tool, '{"mailbox":"gdk","message_id":"m1"}');
  try
    const Summary = TToolCall.Structured(FirstAnswer).GetValue<string>('summary');
    Assert.Contains(Summary, 'Quarterly numbers');
    Assert.Contains(Summary, 'anna@other.example.test');
  finally
    FirstAnswer.Free;
  end;

  const Answer = Confirm(Tool, '{"mailbox":"gdk","message_id":"m1"}');
  Assert.Contains(Answer, 'Deleted Items');

  Assert.Contains(FTransport.LastRequest.Url, '/messages/m1/move');
  const Body = RequestBody(FTransport.RequestCount - 1);
  try
    Assert.AreEqual('deleteditems', Body.GetValue<string>('destinationId'));
  finally
    Body.Free;
  end;
end;

procedure TMailToolsTests.MoveAcceptsWellKnownFolderName;
begin
  FTransport.Respond(201, '{"id":"m1-moved"}');
  const Tool: IMCPTool = TMailMoveTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","message_id":"m1","destination_folder":"Archive"}');
  try
    Assert.IsFalse(TToolCall.IsError(CallResult), CallResult.ToJSON);
    Assert.AreEqual('m1-moved', TToolCall.Structured(CallResult).GetValue<string>('message_id'));

    const Body = RequestBody(0);
    try
      Assert.AreEqual('archive', Body.GetValue<string>('destinationId'));
    finally
      Body.Free;
    end;
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.MarkReadSendsIsRead;
begin
  FTransport.Respond(200, '{"id":"m1"}');
  const Tool: IMCPTool = TMailMarkReadTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","message_id":"m1","is_read":true}');
  try
    Assert.IsFalse(TToolCall.IsError(CallResult), CallResult.ToJSON);
    Assert.AreEqual('PATCH', FTransport.LastRequest.Method);
    Assert.Contains(FTransport.LastRequest.Body, '"isRead":true');
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.SharedMailboxRequestsUseUsersPath;
begin
  FTransport.Respond(200, EmptyList);
  const Tool: IMCPTool = TMailListTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"sales"}');
  try
    Assert.IsFalse(TToolCall.IsError(CallResult), CallResult.ToJSON);
    Assert.Contains(FTransport.LastRequest.Url, '/users/sales');
    Assert.IsFalse(FTransport.LastRequest.Url.Contains('/me/'), 'A shared mailbox must not be read through /me');
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.ToolsCarryTheirAnnotations;
begin
  const Search = TMailSearchTool.Create(FServices);
  const SearchTool: IMCPTool = Search;
  Assert.IsTrue(Search.GetAnnotations.GetValue<Boolean>('readOnlyHint'));
  Assert.AreEqual('mail_search', SearchTool.Name);

  const Send = TMailSendTool.Create(FServices);
  const SendTool: IMCPTool = Send;
  Assert.IsFalse(Send.GetAnnotations.GetValue<Boolean>('readOnlyHint'));
  Assert.IsTrue(Send.GetAnnotations.GetValue<Boolean>('destructiveHint'));
  Assert.IsTrue(Send.GetAnnotations.GetValue<Boolean>('openWorldHint'));
  Assert.IsNull(SendTool.OutputSchema, 'A confirmed tool has two answer shapes and publishes no output schema');

  const Draft = TMailCreateDraftTool.Create(FServices);
  const DraftTool: IMCPTool = Draft;
  Assert.IsFalse(Draft.GetAnnotations.GetValue<Boolean>('destructiveHint'));
  Assert.AreEqual('mail_create_draft', DraftTool.Name);
end;

procedure TMailToolsTests.MoveToDeletedItemsPointsToMailDelete;
begin
  FTransport.Respond(201, '{"id":"m1-moved"}');
  const Tool: IMCPTool = TMailMoveTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","message_id":"m1","destination_folder":"DeletedItems"}');
  try
    Assert.IsTrue(TToolCall.IsError(CallResult), CallResult.ToJSON);
    Assert.Contains(TToolCall.Text(CallResult), 'mail_delete');
    Assert.AreEqual(0, FTransport.RequestCount);
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.MoveToRecoverableItemsPointsToMailDelete;
begin
  FTransport.Respond(201, '{"id":"m1-moved"}');
  const Tool: IMCPTool = TMailMoveTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","message_id":"m1","destination_folder":"RecoverableItemsDeletions"}');
  try
    Assert.IsTrue(TToolCall.IsError(CallResult), CallResult.ToJSON);
    Assert.Contains(TToolCall.Text(CallResult), 'mail_delete');
    Assert.AreEqual(0, FTransport.RequestCount);
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.AttachmentMissingFromListIsNotDownloaded;
begin
  FTransport.Respond(200, '{"value":[{"id":"a1","name":"note.txt","contentType":"text/plain","size":5}]}');
  FTransport.Respond(200, '{"@odata.type":"#microsoft.graph.fileAttachment","id":"a2","name":"big.bin","size":5,"contentBytes":"SGVsbG8="}');
  const Tool: IMCPTool = TMailGetAttachmentTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","message_id":"m1","attachment_id":"a2"}');
  try
    Assert.IsTrue(TToolCall.IsError(CallResult), CallResult.ToJSON);
    Assert.Contains(TToolCall.Text(CallResult), 'mail_list_attachments');
    Assert.AreEqual(1, FTransport.RequestCount, 'Only the list is read');
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.SearchEscapesQuotesInQuery;
begin
  FTransport.Respond(200, EmptyList);
  const Tool: IMCPTool = TMailSearchTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","query":"subject:\"Q3 plan\""}');
  try
    Assert.IsFalse(TToolCall.IsError(CallResult), CallResult.ToJSON);
    Assert.Contains(FTransport.LastRequest.Url, '%5C%22Q3');
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.SearchEscapesTrailingBackslash;
begin
  FTransport.Respond(200, EmptyList);
  const Tool: IMCPTool = TMailSearchTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","query":"C:\\temp\\"}');
  try
    Assert.IsFalse(TToolCall.IsError(CallResult), CallResult.ToJSON);
    Assert.Contains(FTransport.LastRequest.Url, 'temp%5C%5C"');
  finally
    CallResult.Free;
  end;
end;

procedure TMailToolsTests.SearchEscapesBackslashBeforeQuote;
begin
  FTransport.Respond(200, EmptyList);
  const Tool: IMCPTool = TMailSearchTool.Create(FServices);

  const CallResult = Call(Tool, '{"mailbox":"gdk","query":"a\\\"b"}');
  try
    Assert.IsFalse(TToolCall.IsError(CallResult), CallResult.ToJSON);
    Assert.Contains(FTransport.LastRequest.Url, 'a%5C%5C%5C%22b');
  finally
    CallResult.Free;
  end;
end;

end.
