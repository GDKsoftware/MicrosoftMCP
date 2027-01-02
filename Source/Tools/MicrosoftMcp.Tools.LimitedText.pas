unit MicrosoftMcp.Tools.LimitedText;

interface

type
  // The part of a long text one answer asks for, in bytes of UTF-8.
  TTextRange = record
    Offset: Int64;
    MaximumLength: Int64;

    // RequestedLength is the max_length of the client; 0, which is also what a call without max_length gives, stands
    // for ServerDefault.
    constructor Create(const Offset: Int64; const RequestedLength: Int64; const ServerDefault: Int64);
  end;

  // One piece of a text of unbounded size from Microsoft Graph: what a single tool answer carries, starting at an
  // offset. Sizes, lengths and offsets are counted in bytes of UTF-8. A piece starts and ends between two characters,
  // never inside a surrogate pair, so the pieces read one after the other are exactly the text. A surrogate without
  // its other half counts as three bytes, the size of the replacement character it becomes in UTF-8.
  TLimitedText = record
  private
    type
      // A run of whole characters: the index of the code unit after it and its size in bytes.
      TCharacterRun = record
        EndIndex: Integer;
        Size: Int64;
      end;

    class procedure GuardOffset(const Offset: Int64; const Skipped: TCharacterRun; const FullText: string); static;

    // MaximumLength, or the size of the character at StartIndex when that is larger: a piece of a text that goes on
    // holds at least one character, so a client that reads on always gets further.
    class function PieceSizeLimit(const FullText: string; const StartIndex: Integer; const MaximumLength: Int64): Int64; static;

    // The longest run of whole characters from StartIndex that is at most MaximumSize bytes.
    class function ReadRun(const FullText: string; const StartIndex: Integer; const MaximumSize: Int64): TCharacterRun; static;
    class function EncodedSizeAt(const FullText: string; const Index: Integer): Integer; static;
    class function IsSurrogatePairAt(const FullText: string; const Index: Integer): Boolean; static;
    class function EncodedSize(const CodeUnit: Char): Integer; static;

  public
    // The most one answer carries, whatever a client or the server setting asks for.
    const MaximumBytes = 1024 * 1024;
    // What one answer carries when neither the client nor the server setting says otherwise.
    const DefaultLength = 64 * 1024;
    const MinimumLength = 1;

    const OffsetDescription = 'Byte position in the long text where this answer starts: the next_offset of an earlier answer that had ' +
                              'truncated true. 0 (default) reads from the start';
    const MaxLengthSchemaName = 'max_length';
    const MaxLengthDescription = 'Most bytes of the long text in one answer, from 1 to 1048576. Without it the server uses its own default; ' +
                                 'next_offset in the answer shows how far the answer got';

    var Text: string;
    // True when text follows this piece.
    var IsTruncated: Boolean;
    // The size of the whole text, not of this piece.
    var FullSize: Int64;
    // Where the piece that follows starts; FullSize when nothing follows.
    var NextOffset: Int64;

    class function IsValidLength(const MaximumLength: Int64): Boolean; static;

    // Raises EToolArgumentError when the offset of Range is negative, past the end of the text or inside a character,
    // and when its length is not from MinimumLength to MaximumBytes. A character larger than the length still comes
    // whole: a piece of a text that goes on is never empty.
    constructor Create(const FullText: string; const Range: TTextRange);
  end;

implementation

uses
  System.SysUtils,
  System.Character,
  System.Math,
  MicrosoftMcp.Tools.Exceptions;

const
  OneByteLimit = #$0080;
  TwoByteLimit = #$0800;
  OneByteSize = 1;
  TwoByteSize = 2;
  ThreeByteSize = 3;
  SurrogatePairSize = 4;
  SurrogatePairLength = 2;
  SingleCodeUnitLength = 1;
  FirstIndex = 1;
  NoLengthRequested = 0;

resourcestring
  NegativeOffset = 'offset is %d; it must be 0 or higher.';
  OffsetPastTheEnd = 'offset %d is past the end of the text, which is %d bytes. The text may have changed since the earlier answer; ' +
                     'read it again from offset 0.';
  OffsetInsideCharacter = 'offset %d is not at the start of a character. Pass the next_offset of an earlier answer unchanged; ' +
                          'when the text has changed since that answer, read it again from offset 0.';
  LengthOutOfRange = 'max_length is %d; it must be from %d to %d. Leave it out to read with the default of the server.';

{ TTextRange }

constructor TTextRange.Create(const Offset: Int64; const RequestedLength: Int64; const ServerDefault: Int64);
begin
  Self.Offset := Offset;

  const IsRequested = (RequestedLength <> NoLengthRequested);
  if IsRequested then
    MaximumLength := RequestedLength
  else
    MaximumLength := ServerDefault;
end;

{ TLimitedText }

class function TLimitedText.IsValidLength(const MaximumLength: Int64): Boolean;
begin
  Result := ((MaximumLength >= MinimumLength) and (MaximumLength <= MaximumBytes));
end;

constructor TLimitedText.Create(const FullText: string; const Range: TTextRange);
begin
  const Offset = Range.Offset;

  const IsNegative = (Offset < 0);
  if IsNegative then
    raise EToolArgumentError.CreateFmt(NegativeOffset, [Offset]);

  const HasValidLength = IsValidLength(Range.MaximumLength);
  if not HasValidLength then
    raise EToolArgumentError.CreateFmt(LengthOutOfRange, [Range.MaximumLength, MinimumLength, MaximumBytes]);

  const Skipped = ReadRun(FullText, FirstIndex, Offset);
  GuardOffset(Offset, Skipped, FullText);

  const SizeLimit = PieceSizeLimit(FullText, Skipped.EndIndex, Range.MaximumLength);
  const Piece     = ReadRun(FullText, Skipped.EndIndex, SizeLimit);
  const Rest      = ReadRun(FullText, Piece.EndIndex, High(Int64));

  Text        := FullText.Substring(Skipped.EndIndex - FirstIndex, Piece.EndIndex - Skipped.EndIndex);
  NextOffset  := Offset + Piece.Size;
  FullSize    := NextOffset + Rest.Size;
  IsTruncated := (NextOffset < FullSize);
end;

class procedure TLimitedText.GuardOffset(const Offset: Int64; const Skipped: TCharacterRun; const FullText: string);
begin
  const IsAtBoundary = (Skipped.Size = Offset);
  if IsAtBoundary then
    Exit;

  // The run before the offset stopped short: at the end of the text, or in front of a character the offset lies in.
  const IsPastTheEnd = (Skipped.EndIndex > FullText.Length);
  if IsPastTheEnd then
    raise EToolArgumentError.CreateFmt(OffsetPastTheEnd, [Offset, Skipped.Size]);

  raise EToolArgumentError.CreateFmt(OffsetInsideCharacter, [Offset]);
end;

class function TLimitedText.PieceSizeLimit(const FullText: string; const StartIndex: Integer; const MaximumLength: Int64): Int64;
begin
  const IsAtTheEnd = (StartIndex > FullText.Length);
  if IsAtTheEnd then
    Exit(MaximumLength);

  const FirstCharacterSize = EncodedSizeAt(FullText, StartIndex);

  Result := Max(MaximumLength, FirstCharacterSize);
end;

class function TLimitedText.ReadRun(const FullText: string; const StartIndex: Integer; const MaximumSize: Int64): TCharacterRun;
begin
  var Size: Int64 := 0;
  var Index := StartIndex;

  while Index <= FullText.Length do
  begin
    const CharacterSize = EncodedSizeAt(FullText, Index);
    const IsFitting = (CharacterSize <= MaximumSize - Size);
    if not IsFitting then
      Break;

    // Only a surrogate pair takes four bytes, and it is the only character of two code units.
    const IsPair = (CharacterSize = SurrogatePairSize);
    var CharacterLength := SingleCodeUnitLength;
    if IsPair then
      CharacterLength := SurrogatePairLength;

    Inc(Size, CharacterSize);
    Inc(Index, CharacterLength);
  end;

  Result.EndIndex := Index;
  Result.Size     := Size;
end;

class function TLimitedText.EncodedSizeAt(const FullText: string; const Index: Integer): Integer;
begin
  const IsPair = IsSurrogatePairAt(FullText, Index);
  if IsPair then
    Exit(SurrogatePairSize);

  Result := EncodedSize(FullText[Index]);
end;

class function TLimitedText.IsSurrogatePairAt(const FullText: string; const Index: Integer): Boolean;
begin
  const HasNext = (Index < FullText.Length);

  Result := (HasNext and FullText[Index].IsHighSurrogate and FullText[Index + 1].IsLowSurrogate);
end;

class function TLimitedText.EncodedSize(const CodeUnit: Char): Integer;
begin
  const IsOneByte = (CodeUnit < OneByteLimit);
  if IsOneByte then
    Exit(OneByteSize);

  const IsTwoBytes = (CodeUnit < TwoByteLimit);
  if IsTwoBytes then
    Exit(TwoByteSize);

  Result := ThreeByteSize;
end;

end.
