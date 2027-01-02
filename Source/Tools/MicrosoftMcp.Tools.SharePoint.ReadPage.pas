unit MicrosoftMcp.Tools.SharePoint.ReadPage;

interface

uses
  MCPServer.Types,
  MSGraph.Graph.Http,
  MicrosoftMcp.Mailbox.Resolver.Interfaces,
  MicrosoftMcp.Tools.Base,
  MicrosoftMcp.Tools.LimitedText,
  MicrosoftMcp.Tools.SharePoint.Types,
  MicrosoftMcp.Tools.Services.Interfaces,
  MicrosoftMcp.Tools.GraphId;

type
  TSharePointReadPageParams = class(TSiteParams)
  private
    FPageId: string;
    FOffset: Int64;
    FMaxLength: Int64;

  public
    [GraphId]
    [SchemaName('page_id')]
    [SchemaDescription('Id of the page, from sharepoint_list_pages')]
    property PageId: string read FPageId write FPageId;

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

  TSharePointReadPageTool = class(TMicrosoftTool<TSharePointReadPageParams, TPageContentResponse>)
  protected
    function Run(const Params: TSharePointReadPageParams; const Mailbox: TResolvedMailbox; const Graph: TGraphHttpClient): TPageContentResponse; override;

  public
    const ToolName = 'sharepoint_read_page';

    constructor Create(const Services: IToolServices);
  end;

implementation

uses
  MicrosoftMcp.Tools.Account.Support,
  MicrosoftMcp.Tools.Files.Support;

resourcestring
  ToolDescription = 'Reads one page of a SharePoint site as HTML. ' +
                    'An answer holds one piece of the content, as large as max_length allows or else the default of the server: ' +
                    'when truncated is true, call again with offset set to next_offset to read on. ' +
                    'The mailbox only selects the account; a shared mailbox uses the account behind it.';

{ TSharePointReadPageTool }

constructor TSharePointReadPageTool.Create(const Services: IToolServices);
begin
  inherited Create(Services);

  FName := ToolName;
  FDescription := ToolDescription;
  MarkReadOnly(True);
end;

function TSharePointReadPageTool.Run(const Params: TSharePointReadPageParams; const Mailbox: TResolvedMailbox; const Graph: TGraphHttpClient): TPageContentResponse;
begin
  TAccountSupport.UseOwnAccount(Graph);
  const Page = TFilesSupport.SharePointClient(Graph).GetSitePageContent(Params.SiteId, Params.PageId);

  const Range = TTextRange.Create(Params.Offset, Params.MaxLength, FServices.DefaultMaxLength);
  const Note = TAccountSupport.Note(Mailbox);
  Result := TPageContentResponse.From(Page, Range, Note);
end;

end.
