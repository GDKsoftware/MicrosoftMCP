unit MicrosoftMcp.Tools.Calendar.Respond;

interface

uses
  MCPServer.Types,
  MSGraph.Graph.Http,
  MicrosoftMcp.Mailbox.Resolver.Interfaces,
  MicrosoftMcp.Tools.Base,
  MicrosoftMcp.Tools.Calendar.Types,
  MicrosoftMcp.Tools.Services.Interfaces,
  MicrosoftMcp.Tools.GraphId;

type
  TCalendarRespondParams = class(TConfirmableToolParams)
  private
    FEventId: string;
    FResponse: string;
    FComment: string;
    FSendResponse: Boolean;

  public
    constructor Create;

    [GraphId]
    [SchemaName('event_id')]
    [SchemaDescription('Id of the event, from calendar_list or calendar_search')]
    property EventId: string read FEventId write FEventId;

    [SchemaEnum('accept', 'decline', 'tentative')]
    [SchemaDescription('accept, decline or tentative')]
    property Response: string read FResponse write FResponse;

    [Optional]
    [SchemaDescription('Text for the organizer in the response mail. Only used with send_response true; leave it out otherwise')]
    property Comment: string read FComment write FComment;

    [Optional]
    [SchemaName('send_response')]
    [SchemaDescription('true (default) sends the response to the organizer, which needs confirmation; false only records it in the calendar, ' +
                       'which needs confirmation for a decline only. Use false when the organizer requested no response: Microsoft refuses a ' +
                       'sent response then')]
    property SendResponse: Boolean read FSendResponse write FSendResponse;
  end;

  TCalendarRespondTool = class(TConfirmedMicrosoftTool<TCalendarRespondParams, TCalendarActionResponse>)
  protected
    function NeedsConfirmation(const Params: TCalendarRespondParams): Boolean; override;
    function Summarize(const Params: TCalendarRespondParams; const Mailbox: TResolvedMailbox): string; override;
    function Run(const Params: TCalendarRespondParams; const Mailbox: TResolvedMailbox; const Graph: TGraphHttpClient): TCalendarActionResponse; override;

  public
    const ToolName = 'calendar_respond';

    constructor Create(const Services: IToolServices);
  end;

implementation

uses
  System.SysUtils,
  MicrosoftMcp.Tools.Mail.Support,
  MicrosoftMcp.Tools.Calendar.Answer,
  MicrosoftMcp.Tools.Calendar.Support;

resourcestring
  ToolDescription = 'Answers one invitation in a mailbox calendar: accept, decline or tentative. By default the response is sent to the ' +
                    'organizer, which needs confirmation: the client asks the user, or the first call returns a summary and a ' +
                    'confirmation_token. With send_response false it is only recorded in the calendar; use that when the organizer ' +
                    'requested no response. Recording needs confirmation for a decline only. ' +
                    'For several invitations at once use calendar_respond_many.';
  SummaryFormat = '%s the invitation %s in mailbox %s and send the response to the organizer%s.';
  RecordedSummaryFormat = '%s the invitation %s in mailbox %s without a response to the organizer; the answer is only recorded in the calendar.';
  CommentFormat = ' with the comment "%s"';
  RecordedStatus = 'recorded in the calendar';
  SentStatus = 'sent to the organizer';

{ TCalendarRespondParams }

constructor TCalendarRespondParams.Create;
begin
  inherited Create;

  FSendResponse := True;
end;

{ TCalendarRespondTool }

constructor TCalendarRespondTool.Create(const Services: IToolServices);
begin
  inherited Create(Services);

  FName := ToolName;
  FDescription := ToolDescription;
  MarkChanging(True, True);
end;

function TCalendarRespondTool.NeedsConfirmation(const Params: TCalendarRespondParams): Boolean;
begin
  const Answer = TCalendarAnswer.Parse(Params.Response);

  Result := Answer.NeedsConfirmation(Params.SendResponse);
end;

function TCalendarRespondTool.Summarize(const Params: TCalendarRespondParams; const Mailbox: TResolvedMailbox): string;
begin
  const Answer = TCalendarAnswer.Parse(Params.Response);
  const Event = TCalendarSupport.LoadEvent(FServices.GraphClients, Mailbox, Params.EventId);

  const EventText = TCalendarSupport.EventText(Event);
  const MailboxLabel = TMailSupport.MailboxLabel(Mailbox);

  if Params.SendResponse then
  begin
    var CommentText := '';
    if not Params.Comment.Trim.IsEmpty then
      CommentText := Format(CommentFormat, [Params.Comment]);

    Result := Format(SummaryFormat, [Answer.Text, EventText, MailboxLabel, CommentText]);
  end
  else
  begin
    Result := Format(RecordedSummaryFormat, [Answer.Text, EventText, MailboxLabel]);
  end;
end;

function TCalendarRespondTool.Run(const Params: TCalendarRespondParams; const Mailbox: TResolvedMailbox; const Graph: TGraphHttpClient): TCalendarActionResponse;
begin
  const Answer = TCalendarAnswer.Parse(Params.Response);
  Answer.SendTo(TCalendarSupport.Client(Graph), Params.EventId, Params.Comment, Params.SendResponse);

  if Params.SendResponse then
    Result := TCalendarActionResponse.Done(SentStatus, '')
  else
    Result := TCalendarActionResponse.Done(RecordedStatus, '');
end;

end.
