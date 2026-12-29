unit MicrosoftMcp.Tools.Confirmation;

interface

uses
  System.SysUtils,
  System.Rtti,
  System.JSON,
  MCPServer.Types,
  MicrosoftMcp.Confirm.Interfaces;

{$SCOPEDENUMS ON}

type
  // Stale: an approval that no longer counts, because it was used before, expired, or belongs to other arguments or to
  // an item that changed since.
  TConfirmationAnswer = (None, Accepted, Declined, Cancelled, NotUnderstood, Stale);

  // The confirmation of one tool call. A client that can show a question to its user gets the summary as an
  // elicitation and only an explicit yes of the user counts; a confirmation_token among the arguments is ignored there.
  // Any other client gets the summary with a confirmation_token and confirms by calling again with that token.
  //
  // Both ways use the same one-time token of IConfirmations, bound to the user, the tool and the binding hash. With a
  // question the token travels in the requestState of the MCP library, which the client returns with the answer.
  TToolConfirmation = record
  private
    FConfirmations: IConfirmations;
    FUserId: string;
    FToolName: string;
    FBindingHash: string;
    FAsksUser: Boolean;
    FAnswer: TConfirmationAnswer;

    class function CanAskUser(const Context: IMCPRequestContext): Boolean; static;
    class function ReadUserAnswer(const Response: TJSONObject): TConfirmationAnswer; static;
    class function ReadQuestionToken(const RequestState: TJSONObject): string; static;

    function ReadAnswerToQuestion(const Context: IMCPRequestContext): TConfirmationAnswer;
    function ReadAnswerByToken(const ArgumentToken: string): TConfirmationAnswer;
    function CreateQuestion(const Summary, Token: string): Exception;
    function TokenValue(const Summary, Token: string): TValue;

  public
    // Reads the answer the request carries and uses up the token it belongs to.
    class function Open(const Confirmations: IConfirmations; const Context: IMCPRequestContext;
                        const UserId, ToolName, BindingHash, ArgumentToken: string): TToolConfirmation; static;

    function IsGiven: Boolean;

    // The user answered the question with anything but a yes. The call then does nothing, also when it would need no
    // confirmation by the time the answer arrives.
    function IsRefused: Boolean;
    function Refusal: TValue;

    // Raises EMCPInputRequired with the question for the user, or returns the tool result that holds the token.
    function Ask(const Summary: string): TValue;
  end;

implementation

uses
  MCPServer.Mrtr;

const
  ElicitationCapability = 'elicitation';
  FormCapability = 'elicitation.form';
  UrlCapability = 'elicitation.url';
  QuestionKey = 'confirmation';
  ConfirmField = 'confirm';
  BooleanType = 'boolean';
  ActionMember = 'action';
  DeclineAction = 'decline';
  CancelAction = 'cancel';
  QuestionTokenMember = 'token';
  ConfirmationRequiredMember = 'confirmation_required';
  SummaryMember = 'summary';
  ConfirmationTokenMember = 'confirmation_token';
  NextStepMember = 'next_step';
  NoteMember = 'note';
  CarriedOutMember = 'carried_out';
  AnswerMember = 'answer';
  DeclinedAnswer = 'declined';
  CancelledAnswer = 'cancelled';
  NotUnderstoodAnswer = 'not_understood';

resourcestring
  NextStep = 'Nothing has been done yet. Show the summary to the user and ask for approval. Only after the user agrees, ' +
             'call this tool again with exactly the same arguments plus confirmation_token. The token is valid for 10 minutes and works once.';
  TokenRejected = 'The confirmation_token that was passed is not valid: it was used before (also when that attempt failed), ' +
                  'expired, or was issued for other arguments or for an item that changed since. This is a new one.';
  DeclinedNote = 'The user was asked to confirm and declined. Nothing has been done. Do not call again unless the user asks for it.';
  CancelledNote = 'The user was asked to confirm and closed the question without an answer. Nothing has been done. ' +
                  'Ask the user before calling again.';
  NotUnderstoodNote = 'The answer to the confirmation question could not be read. Nothing has been done. ' +
                      'Call the tool again to ask the user again.';
  NoRefusalFormat = 'Confirmation answer %d is not a refusal.';

{ TToolConfirmation }

class function TToolConfirmation.Open(const Confirmations: IConfirmations; const Context: IMCPRequestContext;
                                      const UserId, ToolName, BindingHash, ArgumentToken: string): TToolConfirmation;
begin
  Result.FConfirmations := Confirmations;
  Result.FUserId        := UserId;
  Result.FToolName      := ToolName;
  Result.FBindingHash   := BindingHash;
  Result.FAsksUser      := CanAskUser(Context);

  if Result.FAsksUser then
    Result.FAnswer := Result.ReadAnswerToQuestion(Context)
  else
    Result.FAnswer := Result.ReadAnswerByToken(ArgumentToken);
end;

class function TToolConfirmation.CanAskUser(const Context: IMCPRequestContext): Boolean;
begin
  // The MCP library only delivers a question in the modern era; a legacy request that needs input fails.
  const IsModern = (Context.Era = TMCPProtocolEra.Modern);
  if not IsModern then
    Exit(False);

  // A client that names its modes and leaves out the form can only open a URL, which cannot show the summary.
  const HasFormMode = (Context.HasClientCapability(FormCapability) or not Context.HasClientCapability(UrlCapability));

  Result := (Context.HasClientCapability(ElicitationCapability) and HasFormMode);
end;

class function TToolConfirmation.ReadQuestionToken(const RequestState: TJSONObject): string;
begin
  Result := '';
  if Assigned(RequestState) then
    Result := RequestState.GetValue<string>(QuestionTokenMember, '');
end;

class function TToolConfirmation.ReadUserAnswer(const Response: TJSONObject): TConfirmationAnswer;
begin
  const Action = Response.GetValue<string>(ActionMember, '');
  if Action = DeclineAction then
    Exit(TConfirmationAnswer.Declined);
  if Action = CancelAction then
    Exit(TConfirmationAnswer.Cancelled);

  // Nil unless the action is accept and the answer holds the form.
  const Form = TMCPInputResponse.ElicitationContent(Response);
  if not Assigned(Form) then
    Exit(TConfirmationAnswer.NotUnderstood);

  const Confirm = Form.GetValue(ConfirmField);
  if not (Confirm is TJSONBool) then
    Exit(TConfirmationAnswer.NotUnderstood);

  if TJSONBool(Confirm).AsBoolean then
    Result := TConfirmationAnswer.Accepted
  else
    Result := TConfirmationAnswer.Declined;
end;

function TToolConfirmation.ReadAnswerToQuestion(const Context: IMCPRequestContext): TConfirmationAnswer;
begin
  var Response: TJSONObject;
  const HasAnswer = Context.TryGetInputResponse(QuestionKey, Response);
  if not HasAnswer then
    Exit(TConfirmationAnswer.None);

  // Whatever the answer is, it uses up its question, so the same answer cannot be sent again.
  const QuestionToken = ReadQuestionToken(Context.RequestState);
  const IsOpenQuestion = FConfirmations.TryRedeem(FUserId, FToolName, FBindingHash, QuestionToken);

  Result := ReadUserAnswer(Response);

  const IsLateApproval = ((Result = TConfirmationAnswer.Accepted) and not IsOpenQuestion);
  if IsLateApproval then
    Result := TConfirmationAnswer.Stale;
end;

function TToolConfirmation.ReadAnswerByToken(const ArgumentToken: string): TConfirmationAnswer;
begin
  if ArgumentToken.IsEmpty then
    Exit(TConfirmationAnswer.None);

  if FConfirmations.TryRedeem(FUserId, FToolName, FBindingHash, ArgumentToken) then
    Result := TConfirmationAnswer.Accepted
  else
    Result := TConfirmationAnswer.Stale;
end;

function TToolConfirmation.IsGiven: Boolean;
begin
  Result := (FAnswer = TConfirmationAnswer.Accepted);
end;

function TToolConfirmation.IsRefused: Boolean;
begin
  Result := (FAnswer in [TConfirmationAnswer.Declined, TConfirmationAnswer.Cancelled, TConfirmationAnswer.NotUnderstood]);
end;

function TToolConfirmation.Refusal: TValue;
begin
  var Answer: string;
  var Note: string;
  case FAnswer of
    TConfirmationAnswer.Declined:
    begin
      Answer := DeclinedAnswer;
      Note   := DeclinedNote;
    end;
    TConfirmationAnswer.Cancelled:
    begin
      Answer := CancelledAnswer;
      Note   := CancelledNote;
    end;
    TConfirmationAnswer.NotUnderstood:
    begin
      Answer := NotUnderstoodAnswer;
      Note   := NotUnderstoodNote;
    end;
  else
    raise ENotSupportedException.CreateFmt(NoRefusalFormat, [Ord(FAnswer)]);
  end;

  const Json = TJSONObject.Create;
  Json.AddPair(CarriedOutMember, TJSONBool.Create(False));
  Json.AddPair(AnswerMember, Answer);
  Json.AddPair(NoteMember, Note);

  Result := TValue.From<TJSONObject>(Json);
end;

function TToolConfirmation.Ask(const Summary: string): TValue;
begin
  const Token = FConfirmations.Issue(FUserId, FToolName, FBindingHash, Summary);

  if FAsksUser then
    raise CreateQuestion(Summary, Token);

  Result := TokenValue(Summary, Token);
end;

function TToolConfirmation.CreateQuestion(const Summary, Token: string): Exception;
begin
  const Form = TMCPInputRequests.FieldSchema(ConfirmField, BooleanType);
  const Requests = TMCPInputRequests.Create;
  Requests.AddElicitation(QuestionKey, Summary, Form);

  const RequestState = TJSONObject.Create;
  RequestState.AddPair(QuestionTokenMember, Token);

  Result := EMCPInputRequired.Create(Requests, RequestState);
end;

function TToolConfirmation.TokenValue(const Summary, Token: string): TValue;
begin
  const Json = TJSONObject.Create;
  Json.AddPair(ConfirmationRequiredMember, TJSONBool.Create(True));
  Json.AddPair(SummaryMember, Summary);
  Json.AddPair(ConfirmationTokenMember, Token);
  Json.AddPair(NextStepMember, NextStep);

  const IsEarlierTokenRejected = (FAnswer = TConfirmationAnswer.Stale);
  if IsEarlierTokenRejected then
    Json.AddPair(NoteMember, TokenRejected);

  Result := TValue.From<TJSONObject>(Json);
end;

end.
