unit MicrosoftMcp.Tools.LimitedText.Response;

interface

uses
  MCPServer.Types,
  MicrosoftMcp.Tools.LimitedText;

type
  // Base of an answer that holds one text of unbounded size: says whether text follows the piece it carries, where
  // that starts and how long the whole text is.
  TLimitedTextResponse = class
  private
    FTruncated: Boolean;
    FFullSize: Int64;
    FNextOffset: Int64;

  public
    // Records where the piece lies in its text; the answer class puts the text of the piece in its own member.
    procedure DescribePiece(const Piece: TLimitedText);

    [SchemaDescription('True when more of the long text follows; call the tool again with offset set to next_offset to read on')]
    property Truncated: Boolean read FTruncated write FTruncated;

    [SchemaName('full_size')]
    [SchemaDescription('Size of the complete long text in bytes of UTF-8')]
    property FullSize: Int64 read FFullSize write FFullSize;

    [SchemaName('next_offset')]
    [SchemaDescription('Byte position where the text after this answer starts; equal to full_size when truncated is false')]
    property NextOffset: Int64 read FNextOffset write FNextOffset;
  end;

implementation

{ TLimitedTextResponse }

procedure TLimitedTextResponse.DescribePiece(const Piece: TLimitedText);
begin
  FTruncated  := Piece.IsTruncated;
  FFullSize   := Piece.FullSize;
  FNextOffset := Piece.NextOffset;
end;

end.
