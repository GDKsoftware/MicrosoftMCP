unit MicrosoftMcp.Tools.Calendar.Get;

interface

uses
  MCPServer.Types,
  MSGraph.Graph.Http,
  MicrosoftMcp.Mailbox.Resolver.Interfaces,
  MicrosoftMcp.Tools.Base,
  MicrosoftMcp.Tools.LimitedText,
  MicrosoftMcp.Tools.Calendar.Types,
  MicrosoftMcp.Tools.Services.Interfaces;

type
  TCalendarGetParams = class(TEventParams)
  private
    FOffset: Int64;
    FMaxLength: Int64;

  public
    [Optional]
    [SchemaMinimum(0)]
    [SchemaDescription(TLimitedText.OffsetDescription)]
    property Offset: Int64 read FOffset write FOffset;

    [Optional]
    [SchemaName(TLimitedText.MaxLengthSchemaName)]
    [SchemaMinimum(TLimitedText.MinimumLength)]
    [SchemaMaximum(TLimitedText.MaximumBytes)]
    [SchemaDescription(TLimitedText.MaxLengthDescription)]
    property MaxLength: Int64 read FMaxLength write FMaxLength;
  end;

  TCalendarGetTool = class(TMicrosoftTool<TCalendarGetParams, TCalendarEventResponse>)
  protected
    function Run(const Params: TCalendarGetParams; const Mailbox: TResolvedMailbox; const Graph: TGraphHttpClient): TCalendarEventResponse; override;

  public
    const ToolName = 'calendar_get';

    constructor Create(const Services: IToolServices);
  end;

implementation

uses
  MicrosoftMcp.Tools.Calendar.Support;

resourcestring
  ToolDescription = 'Reads one event of a mailbox calendar in full: time, location, organizer, attendees with their responses and the body. ' +
                    'An answer holds one piece of the body, as large as max_length allows or else the default of the server: ' +
                    'when truncated is true, call again with offset set to next_offset to read on. ' +
                    'Times in the answer are ISO 8601 UTC.';

{ TCalendarGetTool }

constructor TCalendarGetTool.Create(const Services: IToolServices);
begin
  inherited Create(Services);

  FName := ToolName;
  FDescription := ToolDescription;
  MarkReadOnly(True);
end;

function TCalendarGetTool.Run(const Params: TCalendarGetParams; const Mailbox: TResolvedMailbox; const Graph: TGraphHttpClient): TCalendarEventResponse;
begin
  const Calendar = TCalendarSupport.Client(Graph);
  const Event = Calendar.GetEvent(Params.EventId);

  const Range = TTextRange.Create(Params.Offset, Params.MaxLength, FServices.DefaultMaxLength);
  Result := TCalendarEventResponse.From(Event, Range);
end;

end.
