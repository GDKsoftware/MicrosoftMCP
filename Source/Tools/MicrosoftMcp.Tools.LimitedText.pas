unit MicrosoftMcp.Tools.LimitedText;

interface

type
  // A text of unbounded size from Microsoft Graph, cut to what one tool answer carries. The size is counted in bytes
  // of UTF-8; the cut falls between two characters, never inside a surrogate pair. A surrogate without its other half
  // counts as three bytes, the size of the replacement character it becomes in UTF-8.
  TLimitedText = record
  private
    class function IsSurrogatePairAt(const FullText: string; const Index: Integer): Boolean; static;
    class function EncodedSize(const CodeUnit: Char): Integer; static;

  public
    const MaximumBytes = 1024 * 1024;

    var Text: string;
    var IsTruncated: Boolean;
    // The size of the text before the cut.
    var FullSize: Int64;

    constructor Create(const FullText: string);
  end;

implementation

uses
  System.SysUtils,
  System.Character;

const
  OneByteLimit = #$0080;
  TwoByteLimit = #$0800;
  OneByteSize = 1;
  TwoByteSize = 2;
  ThreeByteSize = 3;
  SurrogatePairSize = 4;
  SurrogatePairLength = 2;

{ TLimitedText }

constructor TLimitedText.Create(const FullText: string);
begin
  var Size: Int64 := 0;
  var FittingLength := 0;

  var Index := 1;
  while Index <= FullText.Length do
  begin
    const IsPair = IsSurrogatePairAt(FullText, Index);
    if IsPair then
    begin
      Inc(Size, SurrogatePairSize);
      Inc(Index, SurrogatePairLength);
    end
    else
    begin
      const CodeUnitSize = EncodedSize(FullText[Index]);
      Inc(Size, CodeUnitSize);
      Inc(Index);
    end;

    const IsFitting = (Size <= MaximumBytes);
    if IsFitting then
      FittingLength := Index - 1;
  end;

  FullSize    := Size;
  IsTruncated := (Size > MaximumBytes);
  Text        := FullText;

  if IsTruncated then
    Text := FullText.Substring(0, FittingLength);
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
