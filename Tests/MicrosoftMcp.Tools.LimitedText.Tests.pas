unit MicrosoftMcp.Tools.LimitedText.Tests;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TLimitedTextTests = class
  private
    function Repeated(const Character: string; const Count: Integer): string;
    function EncodedSize(const Text: string): Int64;

  public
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
  end;

implementation

uses
  System.SysUtils,
  System.Character,
  MicrosoftMcp.Tools.LimitedText;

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
  LoneSurrogateSize = 3;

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

procedure TLimitedTextTests.Create_TextUnderTheLimit_KeepsTheText;
begin
  const Text = 'Dear Anna, h' + AccentedLetter + 'llo ' + EuroSign;
  const Expected = EncodedSize(Text);

  const Limited = TLimitedText.Create(Text);

  Assert.AreEqual(Text, Limited.Text);
  Assert.IsFalse(Limited.IsTruncated);
  Assert.AreEqual<Int64>(Expected, Limited.FullSize);
end;

procedure TLimitedTextTests.Create_EmptyText_IsNotTruncated;
begin
  const Limited = TLimitedText.Create('');

  Assert.AreEqual('', Limited.Text);
  Assert.IsFalse(Limited.IsTruncated);
  Assert.AreEqual<Int64>(0, Limited.FullSize);
end;

procedure TLimitedTextTests.Create_TextOfExactlyTheLimit_KeepsTheText;
begin
  const Text = Repeated(Filler, TLimitedText.MaximumBytes);

  const Limited = TLimitedText.Create(Text);

  Assert.IsFalse(Limited.IsTruncated);
  Assert.AreEqual(TLimitedText.MaximumBytes, Limited.Text.Length);
  Assert.AreEqual<Int64>(TLimitedText.MaximumBytes, Limited.FullSize);
end;

procedure TLimitedTextTests.Create_TextOneByteOverTheLimit_CutsToTheLimit;
begin
  const Text = Repeated(Filler, TLimitedText.MaximumBytes + 1);

  const Limited = TLimitedText.Create(Text);

  Assert.IsTrue(Limited.IsTruncated);
  Assert.AreEqual(TLimitedText.MaximumBytes, Limited.Text.Length);
  Assert.AreEqual<Int64>(TLimitedText.MaximumBytes + 1, Limited.FullSize);
end;

procedure TLimitedTextTests.Create_MultibyteTextOverTheLimit_CutsBetweenCharacters(const CodePoint: Integer; const CharacterSize: Integer);
begin
  // One filler byte in front shifts every character, so the limit never falls on a character boundary by accident.
  const Character: string = Char(CodePoint);
  const FittingCount = (TLimitedText.MaximumBytes - 1) div CharacterSize;
  const Fitting = Filler + Repeated(Character, FittingCount);
  const Text = Fitting + Character;
  const FittingSize = 1 + (FittingCount * CharacterSize);

  const Limited = TLimitedText.Create(Text);

  Assert.IsTrue(Limited.IsTruncated);
  Assert.AreEqual(Fitting, Limited.Text);
  Assert.AreEqual<Int64>(FittingSize, EncodedSize(Limited.Text));
  Assert.AreEqual<Int64>(FittingSize + CharacterSize, Limited.FullSize);
end;

procedure TLimitedTextTests.Create_MultibyteTextOfExactlyTheLimit_KeepsTheText;
begin
  const Text = Repeated(AccentedLetter, TLimitedText.MaximumBytes div AccentedLetterSize);

  const Limited = TLimitedText.Create(Text);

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

  const Limited = TLimitedText.Create(Text);

  Assert.IsTrue(Limited.IsTruncated);
  Assert.AreEqual(Fitting, Limited.Text);

  const LastCodeUnit = Limited.Text[Limited.Text.Length];
  Assert.IsTrue(LastCodeUnit.IsLowSurrogate, 'The text must end with a complete surrogate pair');
  Assert.AreEqual<Int64>(Expected, Limited.FullSize);
end;

procedure TLimitedTextTests.Create_SurrogatePairsOfExactlyTheLimit_KeepsTheText;
begin
  const Text = Repeated(Emoji, TLimitedText.MaximumBytes div EmojiSize);

  const Limited = TLimitedText.Create(Text);

  Assert.IsFalse(Limited.IsTruncated);
  Assert.AreEqual(Text, Limited.Text);
  Assert.AreEqual<Int64>(TLimitedText.MaximumBytes, Limited.FullSize);
end;

procedure TLimitedTextTests.Create_SurrogateWithoutItsOtherHalf_CountsThreeBytes;
begin
  const Text = Filler + HighSurrogate + Filler + HighSurrogate;
  const Expected = 2 * (1 + LoneSurrogateSize);

  const Limited = TLimitedText.Create(Text);

  Assert.AreEqual(Text, Limited.Text);
  Assert.IsFalse(Limited.IsTruncated);
  Assert.AreEqual<Int64>(Expected, Limited.FullSize);
end;

end.
