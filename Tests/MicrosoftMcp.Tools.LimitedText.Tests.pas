unit MicrosoftMcp.Tools.LimitedText.Tests;

interface

uses
  DUnitX.TestFramework,
  MicrosoftMcp.Tools.LimitedText;

type
  [TestFixture]
  TLimitedTextTests = class
  private
    function Repeated(const Character: string; const Count: Integer): string;
    function EncodedSize(const Text: string): Int64;
    function Piece(const Text: string; const Offset: Int64; const MaximumLength: Int64): TLimitedText;
    // The piece from Offset with the largest length a client can ask for.
    function LargestPiece(const Text: string; const Offset: Int64): TLimitedText;
    function CreateMixedText(const Size: Integer): string;
    procedure AssertPiecesAreTheText(const Text: string; const MaximumLength: Int64);

  public
    [Test]
    procedure Range_WithoutRequestedLength_UsesTheServerDefault;

    [Test]
    procedure Range_WithRequestedLength_KeepsIt;

    [Test]
    procedure Create_LengthUnderTheText_CutsToTheLength;

    [Test]
    [TestCase('LowerBound', '1')]
    [TestCase('UpperBound', '1048576')]
    procedure Create_LengthAtABound_ReturnsThatManyBytes(const MaximumLength: Integer);

    [Test]
    [TestCase('Negative', '-1')]
    [TestCase('Zero', '0')]
    [TestCase('OneOverTheUpperBound', '1048577')]
    procedure Create_LengthOutOfRange_Raises(const MaximumLength: Integer);

    [Test]
    [TestCase('TwoBytesInOne', '233,1')]
    [TestCase('ThreeBytesInOne', '8364,1')]
    [TestCase('ThreeBytesInTwo', '8364,2')]
    [TestCase('PairInOne', '128512,1')]
    [TestCase('PairInThree', '128512,3')]
    procedure Create_LengthSmallerThanTheCharacter_ReturnsTheWholeCharacter(const CodePoint: Integer; const MaximumLength: Integer);

    [Test]
    procedure Create_LengthSmallerThanTheNextCharacter_StopsInFrontOfIt;

    [Test]
    procedure Create_OffsetWithLength_ReturnsThatPiece;

    [Test]
    [TestCase('OneByte', '1')]
    [TestCase('TwoBytes', '2')]
    [TestCase('ThreeBytes', '3')]
    [TestCase('FourBytes', '4')]
    [TestCase('FiveBytes', '5')]
    [TestCase('SevenBytes', '7')]
    [TestCase('ThirteenBytes', '13')]
    [TestCase('SixtyFourBytes', '64')]
    procedure Create_SmallPiecesOfMixedText_AreExactlyTheText(const MaximumLength: Integer);

    [Test]
    procedure Create_SmallPiecesOfTextWithLoneSurrogates_AreExactlyTheText;

    [Test]
    procedure Create_PiecesOfTheDefaultLength_AreExactlyTheText;

    [Test]
    procedure Create_TextUnderTheLimit_KeepsTheText;

    [Test]
    procedure Create_EmptyText_IsNotTruncated;

    [Test]
    procedure Create_TextOfExactlyTheLimit_KeepsTheText;

    [Test]
    procedure Create_TextOneByteOverTheLimit_CutsToTheLimit;

    [Test]
    [TestCase('TwoBytes', '233,2')]
    [TestCase('ThreeBytes', '8364,3')]
    procedure Create_MultibyteTextOverTheLimit_CutsBetweenCharacters(const CodePoint: Integer; const CharacterSize: Integer);

    [Test]
    procedure Create_MultibyteTextOfExactlyTheLimit_KeepsTheText;

    [Test]
    procedure Create_SurrogatePairAcrossTheLimit_DropsTheWholePair;

    [Test]
    procedure Create_SurrogatePairsOfExactlyTheLimit_KeepsTheText;

    [Test]
    procedure Create_SurrogateWithoutItsOtherHalf_CountsThreeBytes;

    [Test]
    procedure Create_OffsetOfTheEarlierPiece_ReturnsTheRest;

    [Test]
    procedure Create_OffsetInTheMiddle_ReturnsAPieceOfTheLimit;

    [Test]
    procedure Create_OffsetAtTheEnd_ReturnsNoText;

    // The filler bytes in front move the limit to each position inside a character.
    [Test]
    [TestCase('PairsNotShifted', '128512,0')]
    [TestCase('PairsShiftedOneByte', '128512,1')]
    [TestCase('PairsShiftedTwoBytes', '128512,2')]
    [TestCase('PairsShiftedThreeBytes', '128512,3')]
    [TestCase('ThreeBytesNotShifted', '8364,0')]
    [TestCase('ThreeBytesShiftedOneByte', '8364,1')]
    [TestCase('ThreeBytesShiftedTwoBytes', '8364,2')]
    [TestCase('TwoBytesNotShifted', '233,0')]
    [TestCase('TwoBytesShiftedOneByte', '233,1')]
    procedure Create_PiecesReadInOrder_AreExactlyTheText(const CodePoint: Integer; const FillerCount: Integer);

    [Test]
    procedure Create_PiecesOfMixedText_AreExactlyTheText;

    [Test]
    procedure Create_PiecesOfTextWithLoneSurrogates_AreExactlyTheText;

    [Test]
    procedure Create_NegativeOffset_Raises;

    [Test]
    procedure Create_OffsetPastTheEnd_Raises;

    [Test]
    [TestCase('SecondByteOfTwo', '233,1')]
    [TestCase('SecondByteOfThree', '8364,1')]
    [TestCase('ThirdByteOfThree', '8364,2')]
    [TestCase('SecondByteOfPair', '128512,1')]
    [TestCase('ThirdByteOfPair', '128512,2')]
    [TestCase('FourthByteOfPair', '128512,3')]
    procedure Create_OffsetInsideACharacter_Raises(const CodePoint: Integer; const ByteInCharacter: Integer);
  end;

implementation

uses
  System.SysUtils,
  System.Character,
  MicrosoftMcp.Tools.Exceptions;

const
  Filler = 'a';
  // U+00E9, two bytes in UTF-8.
  AccentedLetter = #$00E9;
  AccentedLetterSize = 2;
  // U+20AC, three bytes in UTF-8.
  EuroSign = #$20AC;
  // U+1F600, four bytes in UTF-8 and a surrogate pair in UTF-16.
  Emoji = #$D83D#$DE00;
  EmojiSize = 4;
  HighSurrogate = #$D83D;
  LowSurrogate = #$DE00;
  LoneSurrogateSize = 3;
  FromTheStart = 0;
  // More than two pieces of the limit in every text read piece by piece.
  PiecewiseSize = (2 * TLimitedText.MaximumBytes) + (TLimitedText.MaximumBytes div 2);
  // The text read in small pieces: long enough for many pieces, short enough for pieces of one byte.
  SmallPiecewiseSize = 1000;
  ServerDefault = 2000;
  // Seven code units and thirteen bytes, with characters of one, two, three and four bytes.
  MixedPattern = Filler + AccentedLetter + EuroSign + Emoji + Filler + AccentedLetter;

{ TLimitedTextTests }

function TLimitedTextTests.Repeated(const Character: string; const Count: Integer): string;
begin
  const Builder = TStringBuilder.Create(Character.Length * Count);
  try
    for var Index := 1 to Count do
    begin
      Builder.Append(Character);
    end;

    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

function TLimitedTextTests.EncodedSize(const Text: string): Int64;
begin
  Result := TEncoding.UTF8.GetByteCount(Text);
end;

function TLimitedTextTests.Piece(const Text: string; const Offset: Int64; const MaximumLength: Int64): TLimitedText;
begin
  const Range = TTextRange.Create(Offset, MaximumLength, ServerDefault);

  Result := TLimitedText.Create(Text, Range);
end;

function TLimitedTextTests.LargestPiece(const Text: string; const Offset: Int64): TLimitedText;
begin
  Result := Piece(Text, Offset, TLimitedText.MaximumBytes);
end;

function TLimitedTextTests.CreateMixedText(const Size: Integer): string;
begin
  const PatternSize = EncodedSize(MixedPattern);

  Result := Repeated(MixedPattern, Size div PatternSize);
end;

// Reads the text as a client does, each piece from the NextOffset of the piece before it. Checks every piece on the
// way (it gets further, it is at most the length or one character, no surrogate pair divided over two pieces) and
// that the pieces together are the text.
procedure TLimitedTextTests.AssertPiecesAreTheText(const Text: string; const MaximumLength: Int64);
begin
  const Pieces = TStringBuilder.Create;
  try
    var Offset: Int64 := FromTheStart;
    var PieceCount := 0;
    var IsTruncated := True;
    var FullSize: Int64 := 0;

    while IsTruncated do
    begin
      Inc(PieceCount);

      const Current = Piece(Text, Offset, MaximumLength);
      const PieceSize = Current.NextOffset - Offset;
      const IsFurther = (PieceSize > 0);
      const IsOneCharacter = (PieceSize <= EmojiSize);
      const IsWithinLength = ((PieceSize <= MaximumLength) or IsOneCharacter);
      const ReadLength = Pieces.Length + Current.Text.Length;
      const EndsInsidePair = ((ReadLength > 0) and (ReadLength < Text.Length) and
                              Text[ReadLength].IsHighSurrogate and
                              Text[ReadLength + 1].IsLowSurrogate);

      Assert.IsTrue(IsFurther, 'A piece of a text that goes on must hold text');
      Assert.IsTrue(IsWithinLength, 'A piece is at most the length, or one character');
      Assert.IsFalse(EndsInsidePair, 'A piece must not end inside a surrogate pair');

      Pieces.Append(Current.Text);
      Offset      := Current.NextOffset;
      IsTruncated := Current.IsTruncated;
      FullSize    := Current.FullSize;
    end;

    const ReadText = Pieces.ToString;
    const IsTheText = (ReadText = Text);
    const HasSeveralPieces = (PieceCount > 1);

    Assert.IsTrue(HasSeveralPieces, 'The text must need more than one piece');
    Assert.IsTrue(IsTheText, 'The pieces read one after the other must be exactly the text');
    Assert.AreEqual<Int64>(FullSize, Offset);
  finally
    Pieces.Free;
  end;
end;

procedure TLimitedTextTests.Create_TextUnderTheLimit_KeepsTheText;
begin
  const Text = 'Dear Anna, h' + AccentedLetter + 'llo ' + EuroSign;
  const Expected = EncodedSize(Text);

  const Limited = LargestPiece(Text, FromTheStart);

  Assert.AreEqual(Text, Limited.Text);
  Assert.IsFalse(Limited.IsTruncated);
  Assert.AreEqual<Int64>(Expected, Limited.FullSize);
  Assert.AreEqual<Int64>(Expected, Limited.NextOffset);
end;

procedure TLimitedTextTests.Create_EmptyText_IsNotTruncated;
begin
  const Limited = LargestPiece('', FromTheStart);

  Assert.AreEqual('', Limited.Text);
  Assert.IsFalse(Limited.IsTruncated);
  Assert.AreEqual<Int64>(0, Limited.FullSize);
  Assert.AreEqual<Int64>(0, Limited.NextOffset);
end;

procedure TLimitedTextTests.Create_TextOfExactlyTheLimit_KeepsTheText;
begin
  const Text = Repeated(Filler, TLimitedText.MaximumBytes);

  const Limited = LargestPiece(Text, FromTheStart);

  Assert.IsFalse(Limited.IsTruncated);
  Assert.AreEqual(TLimitedText.MaximumBytes, Limited.Text.Length);
  Assert.AreEqual<Int64>(TLimitedText.MaximumBytes, Limited.FullSize);
end;

procedure TLimitedTextTests.Create_TextOneByteOverTheLimit_CutsToTheLimit;
begin
  const Text = Repeated(Filler, TLimitedText.MaximumBytes + 1);

  const Limited = LargestPiece(Text, FromTheStart);

  Assert.IsTrue(Limited.IsTruncated);
  Assert.AreEqual(TLimitedText.MaximumBytes, Limited.Text.Length);
  Assert.AreEqual<Int64>(TLimitedText.MaximumBytes + 1, Limited.FullSize);
  Assert.AreEqual<Int64>(TLimitedText.MaximumBytes, Limited.NextOffset);
end;

procedure TLimitedTextTests.Create_MultibyteTextOverTheLimit_CutsBetweenCharacters(const CodePoint: Integer; const CharacterSize: Integer);
begin
  // One filler byte in front shifts every character, so the limit never falls on a character boundary by accident.
  const Character: string = Char(CodePoint);
  const FittingCount = (TLimitedText.MaximumBytes - 1) div CharacterSize;
  const Fitting = Filler + Repeated(Character, FittingCount);
  const Text = Fitting + Character;
  const FittingSize = 1 + (FittingCount * CharacterSize);

  const Limited = LargestPiece(Text, FromTheStart);

  Assert.IsTrue(Limited.IsTruncated);
  Assert.AreEqual(Fitting, Limited.Text);
  Assert.AreEqual<Int64>(FittingSize, EncodedSize(Limited.Text));
  Assert.AreEqual<Int64>(FittingSize + CharacterSize, Limited.FullSize);
  Assert.AreEqual<Int64>(FittingSize, Limited.NextOffset);
end;

procedure TLimitedTextTests.Create_MultibyteTextOfExactlyTheLimit_KeepsTheText;
begin
  const Text = Repeated(AccentedLetter, TLimitedText.MaximumBytes div AccentedLetterSize);

  const Limited = LargestPiece(Text, FromTheStart);

  Assert.IsFalse(Limited.IsTruncated);
  Assert.AreEqual(Text, Limited.Text);
  Assert.AreEqual<Int64>(TLimitedText.MaximumBytes, Limited.FullSize);
end;

procedure TLimitedTextTests.Create_SurrogatePairAcrossTheLimit_DropsTheWholePair;
begin
  const FittingCount = (TLimitedText.MaximumBytes - 1) div EmojiSize;
  const Fitting = Filler + Repeated(Emoji, FittingCount);
  const Text = Fitting + Emoji;
  const Expected = EncodedSize(Text);

  const Limited = LargestPiece(Text, FromTheStart);

  Assert.IsTrue(Limited.IsTruncated);
  Assert.AreEqual(Fitting, Limited.Text);

  const LastCodeUnit = Limited.Text[Limited.Text.Length];
  Assert.IsTrue(LastCodeUnit.IsLowSurrogate, 'The text must end with a complete surrogate pair');
  Assert.AreEqual<Int64>(Expected, Limited.FullSize);
end;

procedure TLimitedTextTests.Create_SurrogatePairsOfExactlyTheLimit_KeepsTheText;
begin
  const Text = Repeated(Emoji, TLimitedText.MaximumBytes div EmojiSize);

  const Limited = LargestPiece(Text, FromTheStart);

  Assert.IsFalse(Limited.IsTruncated);
  Assert.AreEqual(Text, Limited.Text);
  Assert.AreEqual<Int64>(TLimitedText.MaximumBytes, Limited.FullSize);
end;

procedure TLimitedTextTests.Create_SurrogateWithoutItsOtherHalf_CountsThreeBytes;
begin
  const Text = Filler + HighSurrogate + Filler + HighSurrogate;
  const Expected = 2 * (1 + LoneSurrogateSize);

  const Limited = LargestPiece(Text, FromTheStart);

  Assert.AreEqual(Text, Limited.Text);
  Assert.IsFalse(Limited.IsTruncated);
  Assert.AreEqual<Int64>(Expected, Limited.FullSize);
end;

procedure TLimitedTextTests.Create_OffsetOfTheEarlierPiece_ReturnsTheRest;
begin
  const Rest = 'the rest ' + EuroSign;
  const Text = Repeated(Filler, TLimitedText.MaximumBytes) + Rest;
  const First = LargestPiece(Text, FromTheStart);

  const Second = LargestPiece(Text, First.NextOffset);

  Assert.AreEqual(Rest, Second.Text);
  Assert.IsFalse(Second.IsTruncated);
  Assert.AreEqual<Int64>(First.FullSize, Second.FullSize);
  Assert.AreEqual<Int64>(Second.FullSize, Second.NextOffset);
end;

procedure TLimitedTextTests.Create_OffsetInTheMiddle_ReturnsAPieceOfTheLimit;
begin
  const Text = Repeated(Filler, 3 * TLimitedText.MaximumBytes);

  const Middle = LargestPiece(Text, TLimitedText.MaximumBytes);

  Assert.IsTrue(Middle.IsTruncated);
  Assert.AreEqual(TLimitedText.MaximumBytes, Middle.Text.Length);
  Assert.AreEqual<Int64>(2 * TLimitedText.MaximumBytes, Middle.NextOffset);
  Assert.AreEqual<Int64>(3 * TLimitedText.MaximumBytes, Middle.FullSize);
end;

procedure TLimitedTextTests.Create_OffsetAtTheEnd_ReturnsNoText;
begin
  const Text = 'Dear Anna ' + Emoji;
  const Size = EncodedSize(Text);

  const Limited = LargestPiece(Text, Size);

  Assert.AreEqual('', Limited.Text);
  Assert.IsFalse(Limited.IsTruncated);
  Assert.AreEqual<Int64>(Size, Limited.FullSize);
  Assert.AreEqual<Int64>(Size, Limited.NextOffset);
end;

procedure TLimitedTextTests.Create_PiecesReadInOrder_AreExactlyTheText(const CodePoint: Integer; const FillerCount: Integer);
begin
  const Character = Char.ConvertFromUtf32(CodePoint);
  const CharacterSize = EncodedSize(Character);
  const Text = Repeated(Filler, FillerCount) + Repeated(Character, PiecewiseSize div CharacterSize);

  AssertPiecesAreTheText(Text, TLimitedText.MaximumBytes);
end;

procedure TLimitedTextTests.Create_PiecesOfMixedText_AreExactlyTheText;
begin
  // Every piece ends at a different place in the pattern.
  const Text = CreateMixedText(PiecewiseSize);

  AssertPiecesAreTheText(Text, TLimitedText.MaximumBytes);
end;

procedure TLimitedTextTests.Create_SmallPiecesOfMixedText_AreExactlyTheText(const MaximumLength: Integer);
begin
  const Text = CreateMixedText(SmallPiecewiseSize);

  AssertPiecesAreTheText(Text, MaximumLength);
end;

procedure TLimitedTextTests.Create_PiecesOfTheDefaultLength_AreExactlyTheText;
begin
  const Text = CreateMixedText(3 * TLimitedText.DefaultLength);

  AssertPiecesAreTheText(Text, TLimitedText.DefaultLength);
end;

procedure TLimitedTextTests.Range_WithoutRequestedLength_UsesTheServerDefault;
begin
  const Range = TTextRange.Create(FromTheStart, 0, ServerDefault);

  Assert.AreEqual<Int64>(ServerDefault, Range.MaximumLength);
end;

procedure TLimitedTextTests.Range_WithRequestedLength_KeepsIt;
begin
  const Range = TTextRange.Create(7, 5, ServerDefault);

  Assert.AreEqual<Int64>(7, Range.Offset);
  Assert.AreEqual<Int64>(5, Range.MaximumLength);
end;

procedure TLimitedTextTests.Create_LengthUnderTheText_CutsToTheLength;
begin
  const Limited = Piece('Dear Anna', FromTheStart, 4);

  Assert.AreEqual('Dear', Limited.Text);
  Assert.IsTrue(Limited.IsTruncated);
  Assert.AreEqual<Int64>(4, Limited.NextOffset);
  Assert.AreEqual<Int64>(9, Limited.FullSize);
end;

procedure TLimitedTextTests.Create_LengthAtABound_ReturnsThatManyBytes(const MaximumLength: Integer);
begin
  const Text = Repeated(Filler, TLimitedText.MaximumBytes + 1);

  const Limited = Piece(Text, FromTheStart, MaximumLength);

  Assert.IsTrue(Limited.IsTruncated);
  Assert.AreEqual(MaximumLength, Limited.Text.Length);
  Assert.AreEqual<Int64>(MaximumLength, Limited.NextOffset);
end;

procedure TLimitedTextTests.Create_LengthOutOfRange_Raises(const MaximumLength: Integer);
begin
  var Range := Default(TTextRange);
  Range.MaximumLength := MaximumLength;

  Assert.WillRaise(
    procedure
    begin
      TLimitedText.Create('Dear Anna', Range);
    end,
    EToolArgumentError);
end;

procedure TLimitedTextTests.Create_LengthSmallerThanTheCharacter_ReturnsTheWholeCharacter(const CodePoint: Integer; const MaximumLength: Integer);
begin
  const Character = Char.ConvertFromUtf32(CodePoint);
  const CharacterSize = EncodedSize(Character);
  const Text = Character + Filler;

  const Limited = Piece(Text, FromTheStart, MaximumLength);

  Assert.AreEqual(Character, Limited.Text);
  Assert.IsTrue(Limited.IsTruncated);
  Assert.AreEqual<Int64>(CharacterSize, Limited.NextOffset);
end;

procedure TLimitedTextTests.Create_LengthSmallerThanTheNextCharacter_StopsInFrontOfIt;
begin
  const Text = Filler + Emoji;

  const Limited = Piece(Text, FromTheStart, 3);

  Assert.AreEqual(Filler, Limited.Text);
  Assert.IsTrue(Limited.IsTruncated);
  Assert.AreEqual<Int64>(1, Limited.NextOffset);
end;

procedure TLimitedTextTests.Create_OffsetWithLength_ReturnsThatPiece;
begin
  // The euro sign takes bytes 5, 6 and 7.
  const Text = 'Dear ' + EuroSign + 'nna, hello';
  const FullSize = EncodedSize(Text);

  const Limited = Piece(Text, 5, 6);

  Assert.AreEqual(EuroSign + 'nna', Limited.Text);
  Assert.IsTrue(Limited.IsTruncated);
  Assert.AreEqual<Int64>(11, Limited.NextOffset);
  Assert.AreEqual<Int64>(FullSize, Limited.FullSize);
end;

procedure TLimitedTextTests.Create_SmallPiecesOfTextWithLoneSurrogates_AreExactlyTheText;
begin
  const Pattern = Filler + LowSurrogate + HighSurrogate + Filler + Emoji;
  const Text = Repeated(Pattern, SmallPiecewiseSize div Pattern.Length);

  AssertPiecesAreTheText(Text, 2);
end;

procedure TLimitedTextTests.Create_PiecesOfTextWithLoneSurrogates_AreExactlyTheText;
begin
  // A low surrogate in front of a high one: two halves that are no pair, next to a real pair.
  const Pattern = Filler + LowSurrogate + HighSurrogate + Filler + Emoji;
  const PatternSize = 1 + LoneSurrogateSize + LoneSurrogateSize + 1 + EmojiSize;
  const Text = Repeated(Pattern, PiecewiseSize div PatternSize);

  AssertPiecesAreTheText(Text, TLimitedText.MaximumBytes);
end;

procedure TLimitedTextTests.Create_NegativeOffset_Raises;
begin
  Assert.WillRaise(
    procedure
    begin
      LargestPiece('Dear Anna', -1);
    end,
    EToolArgumentError);
end;

procedure TLimitedTextTests.Create_OffsetPastTheEnd_Raises;
begin
  const Text = 'Dear Anna';

  Assert.WillRaise(
    procedure
    begin
      LargestPiece(Text, Text.Length + 1);
    end,
    EToolArgumentError);
end;

procedure TLimitedTextTests.Create_OffsetInsideACharacter_Raises(const CodePoint: Integer; const ByteInCharacter: Integer);
begin
  const Text = Filler + Char.ConvertFromUtf32(CodePoint) + Filler;
  const Offset = 1 + ByteInCharacter;

  Assert.WillRaise(
    procedure
    begin
      LargestPiece(Text, Offset);
    end,
    EToolArgumentError);
end;

end.
