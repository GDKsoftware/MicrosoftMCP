unit MicrosoftMcp.Tools.Mail.GetSignature;

interface

uses
  MCPServer.Types,
  MSGraph.Graph.Http,
  MicrosoftMcp.Mailbox.Resolver.Interfaces,
  MicrosoftMcp.Tools.Base,
  MicrosoftMcp.Tools.LimitedText,
  MicrosoftMcp.Tools.LimitedText.Response,
  MicrosoftMcp.Tools.Services.Interfaces;

type
  TMailGetSignatureParams = class(TMicrosoftToolParams)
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

  TMailSignatureResponse = class(TLimitedTextResponse)
  private
    FSignatureHtml: string;

  public
    [SchemaName('signature_html')]
    [SchemaDescription('The signature as HTML from offset on, at most max_length bytes of it; empty when the mailbox has none')]
    property SignatureHtml: string read FSignatureHtml write FSignatureHtml;
  end;

  TMailGetSignatureTool = class(TMicrosoftTool<TMailGetSignatureParams, TMailSignatureResponse>)
  protected
    function Run(const Params: TMailGetSignatureParams; const Mailbox: TResolvedMailbox; const Graph: TGraphHttpClient): TMailSignatureResponse; override;

  public
    const ToolName = 'mail_get_signature';

    constructor Create(const Services: IToolServices);
  end;

implementation

uses
  MicrosoftMcp.Tools.Mail.Support;

resourcestring
  ToolDescription = 'Returns the signature of a mailbox. mail_create_draft and mail_send add it to the message themselves. ' +
                    'An answer holds one piece of the signature, as large as max_length allows or else the default of the server: ' +
                    'when truncated is true, call again with offset set to next_offset to read on.';

{ TMailGetSignatureTool }

constructor TMailGetSignatureTool.Create(const Services: IToolServices);
begin
  inherited Create(Services);

  FName := ToolName;
  FDescription := ToolDescription;
  MarkReadOnly(True);
end;

function TMailGetSignatureTool.Run(const Params: TMailGetSignatureParams; const Mailbox: TResolvedMailbox; const Graph: TGraphHttpClient): TMailSignatureResponse;
begin
  const FullSignature = TMailSupport.Client(Graph).GetMailboxSignature;
  const Range = TTextRange.Create(Params.Offset, Params.MaxLength, FServices.DefaultMaxLength);
  const Signature = TLimitedText.Create(FullSignature, Range);

  Result := TMailSignatureResponse.Create;
  Result.SignatureHtml := Signature.Text;
  Result.DescribePiece(Signature);
end;

end.
