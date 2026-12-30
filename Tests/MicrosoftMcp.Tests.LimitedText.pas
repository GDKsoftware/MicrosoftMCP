unit MicrosoftMcp.Tests.LimitedText;

interface

uses
  System.JSON;

type
  // What the tool tests share to check the limit on a long text in an answer.
  TLimitedTextCheck = class
  public
    const TruncatedMember = 'truncated';

    // A text of one byte per character that is one byte over the limit.
    class function CreateTextOverTheLimit: string; static;

    // The answer holds the first part of CreateTextOverTheLimit in the given member and says that it is truncated.
    class procedure AssertTruncated(const Answer: TJSONObject; const TextMember: string); static;

    // The answer says that its text is complete and has the given size.
    class procedure AssertComplete(const Answer: TJSONObject; const FullSize: Int64); static;
  end;

implementation

uses
  System.SysUtils,
  DUnitX.TestFramework,
  MicrosoftMcp.Tools.LimitedText;

const
  FullSizeMember = 'full_size';
  Filler = 'a';
  SizeOverTheLimit = TLimitedText.MaximumBytes + 1;

{ TLimitedTextCheck }

class function TLimitedTextCheck.CreateTextOverTheLimit: string;
begin
  Result := StringOfChar(Filler, SizeOverTheLimit);
end;

class procedure TLimitedTextCheck.AssertTruncated(const Answer: TJSONObject; const TextMember: string);
begin
  const Text = Answer.GetValue<string>(TextMember);
  const IsTruncated = Answer.GetValue<Boolean>(TruncatedMember);
  const FullSize = Answer.GetValue<Int64>(FullSizeMember);

  Assert.IsTrue(IsTruncated);
  Assert.AreEqual(TLimitedText.MaximumBytes, Text.Length);
  Assert.AreEqual<Int64>(SizeOverTheLimit, FullSize);
end;

class procedure TLimitedTextCheck.AssertComplete(const Answer: TJSONObject; const FullSize: Int64);
begin
  const IsTruncated = Answer.GetValue<Boolean>(TruncatedMember);
  const ReportedSize = Answer.GetValue<Int64>(FullSizeMember);

  Assert.IsFalse(IsTruncated);
  Assert.AreEqual<Int64>(FullSize, ReportedSize);
end;

end.
