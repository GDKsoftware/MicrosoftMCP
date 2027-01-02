unit MicrosoftMcp.Tools.Contacts.Get;

interface

uses
  MCPServer.Types,
  MSGraph.Graph.Http,
  MicrosoftMcp.Mailbox.Resolver.Interfaces,
  MicrosoftMcp.Tools.Base,
  MicrosoftMcp.Tools.LimitedText,
  MicrosoftMcp.Tools.Contacts.Types,
  MicrosoftMcp.Tools.Services.Interfaces;

type
  TContactsGetParams = class(TContactIdParams)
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

  TContactsGetTool = class(TMicrosoftTool<TContactsGetParams, TContactDetailResponse>)
  protected
    function Run(const Params: TContactsGetParams; const Mailbox: TResolvedMailbox; const Graph: TGraphHttpClient): TContactDetailResponse; override;

  public
    const ToolName = 'contacts_get';

    constructor Create(const Services: IToolServices);
  end;

implementation

uses
  MicrosoftMcp.Tools.Contacts.Support;

resourcestring
  ToolDescription = 'Reads one contact of a mailbox with all its details. ' +
                    'An answer holds one piece of the notes, as large as max_length allows or else the default of the server: ' +
                    'when truncated is true, call again with offset set to next_offset to read on.';

{ TContactsGetTool }

constructor TContactsGetTool.Create(const Services: IToolServices);
begin
  inherited Create(Services);

  FName := ToolName;
  FDescription := ToolDescription;
  MarkReadOnly(True);
end;

function TContactsGetTool.Run(const Params: TContactsGetParams; const Mailbox: TResolvedMailbox; const Graph: TGraphHttpClient): TContactDetailResponse;
begin
  const Contact = TContactsSupport.Client(Graph).GetContact(Params.ContactId);

  const Range = TTextRange.Create(Params.Offset, Params.MaxLength, FServices.DefaultMaxLength);
  Result := TContactDetailResponse.From(Contact, Range);
end;

end.
