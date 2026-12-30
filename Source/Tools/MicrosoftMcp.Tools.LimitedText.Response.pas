unit MicrosoftMcp.Tools.LimitedText.Response;

interface

uses
  MCPServer.Types;

type
  // Base of an answer that holds one text of unbounded size: says whether the text was cut and how long it was.
  TLimitedTextResponse = class
  private
    FTruncated: Boolean;
    FFullSize: Int64;

  public
    // Returns the text as the answer carries it and records the outcome in Truncated and FullSize.
    function ApplyLimit(const Text: string): string;

    [SchemaDescription('True when the long text of this answer is over 1 MB (1048576 bytes of UTF-8); the answer then holds only the start of it')]
    property Truncated: Boolean read FTruncated write FTruncated;

    [SchemaName('full_size')]
    [SchemaDescription('Size of the complete long text in bytes of UTF-8')]
    property FullSize: Int64 read FFullSize write FFullSize;
  end;

implementation

uses
  MicrosoftMcp.Tools.LimitedText;

{ TLimitedTextResponse }

function TLimitedTextResponse.ApplyLimit(const Text: string): string;
begin
  const Limited = TLimitedText.Create(Text);

  FTruncated := Limited.IsTruncated;
  FFullSize  := Limited.FullSize;

  Result := Limited.Text;
end;

end.
