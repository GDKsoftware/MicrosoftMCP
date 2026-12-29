unit MicrosoftMcp.Tools.Calendar.RespondMany;

interface

uses
  MCPServer.Types,
  MSGraph.Graph.Http,
  MSGraph.Graph.Calendar.Interfaces,
  MicrosoftMcp.Mailbox.Resolver.Interfaces,
  MicrosoftMcp.Tools.Base,
  MicrosoftMcp.Tools.Calendar.Answer,
  MicrosoftMcp.Tools.Services.Interfaces;

type
  TCalendarRespondManyParams = class(TConfirmableToolParams)
  private
    FEventIds: TArray<string>;
    FResponse: string;
    FComment: string;
    FSendResponse: Boolean;

  public
    constructor Create;

    [SchemaName('event_ids')]
    [SchemaDescription('Ids of the events, from calendar_list or calendar_search; at most 50')]
    property EventIds: TArray<string> read FEventIds write FEventIds;

    [SchemaEnum('accept', 'decline', 'tentative')]
    [SchemaDescription('accept, decline or tentative; the same answer for every event')]
    property Response: string read FResponse write FResponse;

    [Optional]
    [SchemaDescription('Text for the organizers in the response mails. Only used with send_response true; leave it out otherwise')]
    property Comment: string read FComment write FComment;

    [Optional]
    [SchemaName('send_response')]
    [SchemaDescription('false (default) only records the answers in the calendar, which needs confirmation for a decline only; true sends ' +
                       'them to the organizers, which needs confirmation. Microsoft refuses a sent response when the organizer requested none')]
    property SendResponse: Boolean read FSendResponse write FSendResponse;
  end;

  TCalendarRespondItem = record
    [SchemaName('event_id')]
    EventId: string;

    Status: string;

    [SchemaDescription('Why the answer failed; empty when it succeeded')]
    Error: string;
  end;

  TCalendarRespondManyResponse = class
  private
    FResults: TArray<TCalendarRespondItem>;
    FSucceeded: Integer;
    FFailed: Integer;

  public
    property Results: TArray<TCalendarRespondItem> read FResults write FResults;
    property Succeeded: Integer read FSucceeded write FSucceeded;
    property Failed: Integer read FFailed write FFailed;

    procedure Add(const Item: TCalendarRespondItem);
  end;

  // Answers many invitations in one call. One failing event does not stop the others: each gets its own result.
  TCalendarRespondManyTool = class(TConfirmedMicrosoftTool<TCalendarRespondManyParams, TCalendarRespondManyResponse>)
  private
    class procedure CheckEventIds(const EventIds: TArray<string>); static;

    function EventLine(const Mailbox: TResolvedMailbox; const EventId: string): string;
    function Respond(const Calendar: ICalendarClient; const Answer: TCalendarAnswer; const Params: TCalendarRespondManyParams;
                     const EventId: string; const Mailbox: TResolvedMailbox): TCalendarRespondItem;

  protected
    function NeedsConfirmation(const Params: TCalendarRespondManyParams): Boolean; override;
    function Summarize(const Params: TCalendarRespondManyParams; const Mailbox: TResolvedMailbox): string; override;
    function Run(const Params: TCalendarRespondManyParams; const Mailbox: TResolvedMailbox; const Graph: TGraphHttpClient): TCalendarRespondManyResponse; override;

  public
    const ToolName = 'calendar_respond_many';
    const MaxEvents = 50;

    constructor Create(const Services: IToolServices);
  end;

implementation

uses
  System.SysUtils,
  MicrosoftMcp.Tools.Exceptions,
  MicrosoftMcp.Tools.GraphId,
  MicrosoftMcp.Tools.Mail.Support,
  MicrosoftMcp.Tools.Calendar.Support,
  MicrosoftMcp.Tools.Support;

resourcestring
  ToolDescription = 'Answers several invitations in a mailbox calendar at once: accept, decline or tentative, the same answer for each. ' +
                    'By default the answers are only recorded in the calendar, without mail to the organizers. With send_response true ' +
                    'they are sent to the organizers. Sending, and declining in either way, needs one confirmation for all events: ' +
                    'the client asks the user, or the first call returns a summary and a confirmation_token. ' +
                    'The answer lists the result per event; one failure does not stop the others.';
  SummaryFormat = '%s %d invitations in mailbox %s and send the responses to the organizers%s:';
  RecordedSummaryFormat = '%s %d invitations in mailbox %s without a response to the organizers; the answers are only recorded in the calendar:';
  CommentFormat = ' with the comment "%s"';
  EventLineFormat = '- %s';
  UnreadableEventFormat = '- event %s (could not be read)';
  NoEvents = 'The parameter "event_ids" must hold at least one event id.';
  TooManyEventsFormat = 'The parameter "event_ids" holds %d ids; at most %d are allowed in one call.';
  InvalidIdFormat = 'The value "%s" in event_ids is not a valid Microsoft Graph id. Use an id exactly as another tool returned it.';
  RecordedStatus = 'recorded in the calendar';
  SentStatus = 'sent to the organizer';
  FailedStatus = 'failed';

{ TCalendarRespondManyParams }

constructor TCalendarRespondManyParams.Create;
begin
  inherited Create;

  FSendResponse := False;
end;

{ TCalendarRespondManyResponse }

procedure TCalendarRespondManyResponse.Add(const Item: TCalendarRespondItem);
begin
  FResults := FResults + [Item];

  if Item.Error.IsEmpty then
    Inc(FSucceeded)
  else
    Inc(FFailed);
end;

{ TCalendarRespondManyTool }

class procedure TCalendarRespondManyTool.CheckEventIds(const EventIds: TArray<string>);
begin
  if Length(EventIds) = 0 then
    raise EToolArgumentError.Create(NoEvents);

  if Length(EventIds) > MaxEvents then
    raise EToolArgumentError.CreateFmt(TooManyEventsFormat, [Length(EventIds), MaxEvents]);

  for var EventId in EventIds do
  begin
    const IsUsable = ((not EventId.Trim.IsEmpty) and TGraphIdGuard.IsValid(EventId));
    if not IsUsable then
      raise EToolArgumentError.CreateFmt(InvalidIdFormat, [EventId]);
  end;
end;

constructor TCalendarRespondManyTool.Create(const Services: IToolServices);
begin
  inherited Create(Services);

  FName := ToolName;
  FDescription := ToolDescription;
  MarkChanging(True, True);
end;

function TCalendarRespondManyTool.NeedsConfirmation(const Params: TCalendarRespondManyParams): Boolean;
begin
  const Answer = TCalendarAnswer.Parse(Params.Response);
  CheckEventIds(Params.EventIds);

  Result := Answer.NeedsConfirmation(Params.SendResponse);
end;

function TCalendarRespondManyTool.Summarize(const Params: TCalendarRespondManyParams; const Mailbox: TResolvedMailbox): string;
begin
  const Answer = TCalendarAnswer.Parse(Params.Response);

  const EventCount = Length(Params.EventIds);
  const MailboxLabel = TMailSupport.MailboxLabel(Mailbox);

  if Params.SendResponse then
  begin
    var CommentText := '';
    if not Params.Comment.Trim.IsEmpty then
      CommentText := Format(CommentFormat, [Params.Comment]);

    Result := Format(SummaryFormat, [Answer.Text, EventCount, MailboxLabel, CommentText]);
  end
  else
  begin
    Result := Format(RecordedSummaryFormat, [Answer.Text, EventCount, MailboxLabel]);
  end;

  for var EventId in Params.EventIds do
  begin
    Result := Result + sLineBreak + EventLine(Mailbox, EventId);
  end;
end;

function TCalendarRespondManyTool.EventLine(const Mailbox: TResolvedMailbox; const EventId: string): string;
begin
  // One event that cannot be read must not block the summary of the others; answering it will report the cause.
  try
    const Event = TCalendarSupport.LoadEvent(FServices.GraphClients, Mailbox, EventId);
    Result := Format(EventLineFormat, [TCalendarSupport.EventText(Event)]);
  except
    on E: Exception do
    begin
      if TToolSupport.IsServerHandled(E) then
        raise;

      Result := Format(UnreadableEventFormat, [EventId]);
    end;
  end;
end;

function TCalendarRespondManyTool.Run(const Params: TCalendarRespondManyParams; const Mailbox: TResolvedMailbox; const Graph: TGraphHttpClient): TCalendarRespondManyResponse;
begin
  const Answer = TCalendarAnswer.Parse(Params.Response);
  CheckEventIds(Params.EventIds);

  const Calendar = TCalendarSupport.Client(Graph);
  Result := TCalendarRespondManyResponse.Create;
  for var EventId in Params.EventIds do
  begin
    Result.Add(Respond(Calendar, Answer, Params, EventId, Mailbox));
  end;
end;

function TCalendarRespondManyTool.Respond(const Calendar: ICalendarClient; const Answer: TCalendarAnswer; const Params: TCalendarRespondManyParams;
                                          const EventId: string; const Mailbox: TResolvedMailbox): TCalendarRespondItem;
begin
  Result := Default(TCalendarRespondItem);
  Result.EventId := EventId;

  try
    Answer.SendTo(Calendar, EventId, Params.Comment, Params.SendResponse);

    if Params.SendResponse then
      Result.Status := SentStatus
    else
      Result.Status := RecordedStatus;
  except
    on E: Exception do
    begin
      if TToolSupport.IsServerHandled(E) then
        raise;

      Result.Status := FailedStatus;
      Result.Error := TToolSupport.FailureMessage(FServices.Errors, E, Mailbox.Mailbox, ToolName);
    end;
  end;
end;

end.
