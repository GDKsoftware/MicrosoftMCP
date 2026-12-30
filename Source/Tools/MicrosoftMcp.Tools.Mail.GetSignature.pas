unit MicrosoftMcp.Tools.Mail.GetSignature;

interface

uses
  MCPServer.Types,
  MSGraph.Graph.Http,
  MicrosoftMcp.Mailbox.Resolver.Interfaces,
  MicrosoftMcp.Tools.Base,
  MicrosoftMcp.Tools.LimitedText.Response,
  MicrosoftMcp.Tools.Services.Interfaces;

type
  TMailSignatureResponse = class(TLimitedTextResponse)
  private
    FSignatureHtml: string;

  public
    [SchemaName('signature_html')]
    [SchemaDescription('The signature as HTML; empty when the mailbox has none, only its start when truncated is true')]
    property SignatureHtml: string read FSignatureHtml write FSignatureHtml;
  end;

  TMailGetSignatureTool = class(TMicrosoftTool<TMicrosoftToolParams, TMailSignatureResponse>)
  protected
    function Run(const Params: TMicrosoftToolParams; const Mailbox: TResolvedMailbox; const Graph: TGraphHttpClient): TMailSignatureResponse; override;

  public
    const ToolName = 'mail_get_signature';

    constructor Create(const Services: IToolServices);
  end;

implementation

uses
  MicrosoftMcp.Tools.Mail.Support;

resourcestring
  ToolDescription = 'Returns the signature of a mailbox. mail_create_draft and mail_send add it to the message themselves. ' +
                    'A signature over 1 MB is cut off: truncated is then true and full_size gives the size of the complete signature in bytes.';

{ TMailGetSignatureTool }

constructor TMailGetSignatureTool.Create(const Services: IToolServices);
begin
  inherited Create(Services);

  FName := ToolName;
  FDescription := ToolDescription;
  MarkReadOnly(True);
end;

function TMailGetSignatureTool.Run(const Params: TMicrosoftToolParams; const Mailbox: TResolvedMailbox; const Graph: TGraphHttpClient): TMailSignatureResponse;
begin
  const Signature = TMailSupport.Client(Graph).GetMailboxSignature;

  Result := TMailSignatureResponse.Create;
  Result.SignatureHtml := Result.ApplyLimit(Signature);
end;

end.
