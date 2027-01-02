unit MicrosoftMcp.Tools.Files.Support;

interface

uses
  System.SysUtils,
  System.Rtti,
  MSGraph.Graph.Http,
  MSGraph.Graph.Drive.Types,
  MSGraph.Graph.SharePoint.Interfaces,
  MicrosoftMcp.Mailbox.Resolver.Interfaces,
  MicrosoftMcp.Tools.LimitedText;

type
  // Helpers the SharePoint and OneDrive tools share: the 10 MB rule, text detection, the answer of a file read and the
  // texts of the confirmation summaries.
  TFilesSupport = class
  private
    class function HasTextMimeType(const MimeType: string): Boolean; static;
    class function HasTextExtension(const Name: string): Boolean; static;
    class function HasNulByte(const Bytes: TBytes): Boolean; static;
    class function DecodeText(const Bytes: TBytes): string; static;
    class function ReadText(const Name: string; const Bytes: TBytes; const IsTextContent: Boolean; const Range: TTextRange): TLimitedText; static;
    class function AddPieceNotice(const Header: string; const Offset: Int64; const Content: TLimitedText): string; static;

  public
    const MaximumBytes = 10 * 1024 * 1024;

    class function SharePointClient(const Graph: TGraphHttpClient): ISharePointClient; static;

    // Raises a clear error when the content is larger than MaximumBytes; called before the content is fetched.
    class procedure GuardSize(const Name: string; const Size: Int64); static;

    // Raises EToolArgumentError when the path addresses the root of the drive (empty or only slashes).
    class procedure GuardItemPath(const Path: string); static;

    // Text (UTF-8) when the MIME type or the extension says so and the bytes hold no NUL; everything else is binary.
    // Office formats are binary: Graph's format conversion is not used.
    class function IsText(const MimeType, Name: string; const Bytes: TBytes): Boolean; static;

    // Text goes into a text block, anything else into an embedded resource; the structured content describes both.
    // Of text the answer carries the piece Range asks for; the first text block and the structured content say which
    // piece it is. Raises EToolArgumentError for a range TLimitedText refuses and for an offset on an embedded
    // resource, which always comes whole.
    class function ReadResult(const Name, MimeType: string; const Bytes: TBytes; const Range: TTextRange; const Note: string): TValue; static;

    // An item of a OneDrive for a summary: file or folder, its name and its path.
    class function ItemText(const Item: TGraphDriveItem; const Path: string): string; static;

    // The summary followed by the remark that the account behind a shared mailbox is used; unchanged for an own mailbox.
    class function WithAccountNote(const Summary: string; const Mailbox: TResolvedMailbox): string; static;
  end;

implementation

uses
  System.NetEncoding,
  System.JSON,
  MCPServer.Tool.Result,
  MCPServer.Serializer,
  MSGraph.Graph.SharePoint,
  MicrosoftMcp.Tools.Exceptions,
  MicrosoftMcp.Tools.Account.Support,
  MicrosoftMcp.Tools.Files.Types;

const
  DefaultContentType = 'application/octet-stream';
  UriFormat = 'file-content:///%s';
  TextPrefix = 'text/';
  TextMimeTypes: array[0..8] of string = ('application/json', 'application/xml', 'application/javascript', 'application/x-yaml',
                                           'application/yaml', 'application/sql', 'application/x-sh', 'application/x-www-form-urlencoded',
                                           'application/ecmascript');
  TextSuffixes: array[0..1] of string = ('+json', '+xml');
  TextExtensions: array[0..39] of string = ('.txt', '.md', '.markdown', '.csv', '.tsv', '.json', '.xml', '.html', '.htm', '.css', '.js', '.mjs', '.ts',
                                            '.yaml', '.yml', '.ini', '.log', '.sql', '.sh', '.ps1', '.bat', '.cmd', '.cfg', '.conf', '.toml',
                                            '.svg', '.py', '.pas', '.dpr', '.dfm', '.cs', '.java', '.c', '.cpp', '.h', '.go', '.rs', '.php',
                                            '.ics', '.eml');
  ByteOrderMark = #$FEFF;
  HeaderWithNoteFormat = '%s%s%s';
  SummaryWithNoteFormat = '%s %s';

resourcestring
  TooLarge = 'The file "%s" is %d bytes; files over 10 MB cannot be read or uploaded through this tool.';
  Described = 'File "%s", %s, %d bytes, as %s.';
  DescribedPiece = '%s The text below is bytes %d up to %d of %d.';
  DescribedMore = '%s Call again with offset %d to read on.';
  OffsetOnResource = 'offset applies to text; "%s" comes as an embedded resource, so read it without offset.';
  AsText = 'text';
  AsResource = 'an embedded resource';
  RootPath = 'Give the path of a file or folder in path; the root of the OneDrive itself cannot be used here.';
  FileItemFormat = 'file "%s" (%s)';
  FolderItemFormat = 'folder "%s" (%s)';

{ TFilesSupport }

class function TFilesSupport.SharePointClient(const Graph: TGraphHttpClient): ISharePointClient;
begin
  Result := TSharePointClient.Create(Graph, False);
end;

class procedure TFilesSupport.GuardItemPath(const Path: string);
begin
  const ItemPath = Path.Trim([' ', '/']);
  if ItemPath.IsEmpty then
    raise EToolArgumentError.Create(RootPath);
end;

class procedure TFilesSupport.GuardSize(const Name: string; const Size: Int64);
begin
  if Size > MaximumBytes then
    raise EToolError.CreateFmt(TooLarge, [Name, Size]);
end;

class function TFilesSupport.IsText(const MimeType, Name: string; const Bytes: TBytes): Boolean;
begin
  const SaysText = (HasTextMimeType(MimeType) or HasTextExtension(Name));

  Result := (SaysText and not HasNulByte(Bytes));
end;

class function TFilesSupport.HasTextMimeType(const MimeType: string): Boolean;
begin
  const BareType = MimeType.Split([';'])[0].Trim.ToLower;
  if BareType.StartsWith(TextPrefix) then
    Exit(True);

  for var TextType in TextMimeTypes do
  begin
    if BareType = TextType then
      Exit(True);
  end;

  for var Suffix in TextSuffixes do
  begin
    if BareType.EndsWith(Suffix) then
      Exit(True);
  end;

  Result := False;
end;

class function TFilesSupport.HasTextExtension(const Name: string): Boolean;
begin
  const Lowered = Name.ToLower;

  for var Extension in TextExtensions do
  begin
    if Lowered.EndsWith(Extension) then
      Exit(True);
  end;

  Result := False;
end;

class function TFilesSupport.HasNulByte(const Bytes: TBytes): Boolean;
begin
  for var Value in Bytes do
  begin
    if Value = 0 then
      Exit(True);
  end;

  Result := False;
end;

class function TFilesSupport.DecodeText(const Bytes: TBytes): string;
begin
  Result := TEncoding.UTF8.GetString(Bytes);

  const HasMark = Result.StartsWith(ByteOrderMark);
  if HasMark then
    Result := Result.Substring(1);
end;

class function TFilesSupport.ReadResult(const Name, MimeType: string; const Bytes: TBytes; const Range: TTextRange; const Note: string): TValue;
begin
  var ContentType := MimeType;
  if ContentType.IsEmpty then
    ContentType := DefaultContentType;

  const IsTextContent = IsText(MimeType, Name, Bytes);
  const Content = ReadText(Name, Bytes, IsTextContent, Range);

  const Info = TFileReadInfo.Create;
  try
    Info.Name        := Name;
    Info.ContentType := ContentType;
    Info.Size        := Length(Bytes);
    Info.IsText      := IsTextContent;
    Info.Note        := Note;
    Info.DescribePiece(Content);

    const Structured = TJSONObject.Create;
    TMCPSerializer.Serialize(Info, Structured);

    var Kind := AsResource;
    if IsTextContent then
      Kind := AsText;

    var Header := Format(Described, [Name, ContentType, Length(Bytes), Kind]);
    Header := AddPieceNotice(Header, Range.Offset, Content);

    if not Note.IsEmpty then
      Header := Format(HeaderWithNoteFormat, [Header, sLineBreak, Note]);

    const ToolResult = TMCPToolResult.Create;
    ToolResult.AddText(Header);

    if IsTextContent then
      ToolResult.AddText(Content.Text)
    else
      ToolResult.AddEmbeddedBlob(Format(UriFormat, [TNetEncoding.URL.Encode(Name)]), ContentType, Bytes);

    ToolResult.SetStructuredContent(Structured);

    Result := TValue.From<TMCPToolResult>(ToolResult);
  finally
    Info.Free;
  end;
end;

class function TFilesSupport.ReadText(const Name: string; const Bytes: TBytes; const IsTextContent: Boolean; const Range: TTextRange): TLimitedText;
begin
  const HasOffset = (Range.Offset <> 0);
  const IsOffsetOnResource = (HasOffset and not IsTextContent);
  if IsOffsetOnResource then
    raise EToolArgumentError.CreateFmt(OffsetOnResource, [Name]);

  // An embedded resource has no text: its piece is empty and nothing follows it.
  var Decoded := '';
  if IsTextContent then
    Decoded := DecodeText(Bytes);

  Result := TLimitedText.Create(Decoded, Range);
end;

class function TFilesSupport.AddPieceNotice(const Header: string; const Offset: Int64; const Content: TLimitedText): string;
begin
  const IsWholeText = ((Offset = 0) and not Content.IsTruncated);
  if IsWholeText then
    Exit(Header);

  Result := Format(DescribedPiece, [Header, Offset, Content.NextOffset, Content.FullSize]);

  if Content.IsTruncated then
    Result := Format(DescribedMore, [Result, Content.NextOffset]);
end;

class function TFilesSupport.ItemText(const Item: TGraphDriveItem; const Path: string): string;
begin
  const IsFolder = (Item.Kind = TGraphDriveItemKind.FolderItem);
  if IsFolder then
    Result := Format(FolderItemFormat, [Item.Name, Path])
  else
    Result := Format(FileItemFormat, [Item.Name, Path]);
end;

class function TFilesSupport.WithAccountNote(const Summary: string; const Mailbox: TResolvedMailbox): string;
begin
  const Note = TAccountSupport.Note(Mailbox);
  if Note.IsEmpty then
    Result := Summary
  else
    Result := Format(SummaryWithNoteFormat, [Summary, Note]);
end;

end.
