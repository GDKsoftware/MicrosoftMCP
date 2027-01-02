unit MicrosoftMcp.Tests.LimitedText;

interface

uses
  System.JSON,
  MCPServer.Tool.Base;

type
  // What the tool tests share to check the piece of a long text in an answer and reading on from an offset. The limit
  // of these helpers is TLimitedText.DefaultLength: what an answer carries when the call passes no max_length.
  TLimitedTextCheck = class
  private
    class procedure AssertFitsOutputSchema(const Tool: IMCPTool; const Answer: TJSONObject); static;
    class procedure AssertIsOptional(const InputSchema: TJSONObject; const Name: string); static;

  public
    const TruncatedMember = 'truncated';

    // A text of one byte per character that is one byte over the limit.
    class function CreateTextOverTheLimit: string; static;

    // A text over the limit whose characters of four bytes lie across the limit: one filler byte and then surrogate pairs.
    class function CreatePairsOverTheLimit: string; static;

    // The answer holds the first part of CreateTextOverTheLimit in the given member and says that more follows.
    class procedure AssertTruncated(const Answer: TJSONObject; const TextMember: string); static;

    // The answer says that its text is complete and has the given size.
    class procedure AssertComplete(const Answer: TJSONObject; const FullSize: Int64); static;

    // Reads the text piece by piece as the given user, each call with the next_offset of the answer before it, and
    // checks that the pieces are exactly FullText and that every answer fits the output schema of the tool.
    // ArgumentsFormat holds one %d for the offset; TextPath leads from the call result to the text of a piece.
    // The transport must hold an answer for every call.
    class procedure AssertPiecesAreTheText(const Tool: IMCPTool; const Principal, ArgumentsFormat, TextPath, FullText: string); static;

    // The input schema has an optional offset with a minimum of 0 and an optional max_length from 1 to the upper
    // bound; the output schema has next_offset.
    class procedure AssertSchemasDescribeReadingOn(const Tool: IMCPTool); static;

    // The call ended in a tool error whose text holds ExpectedText.
    class procedure AssertRefused(const CallResult: TJSONObject; const ExpectedText: string); static;
  end;

implementation

uses
  System.SysUtils,
  DUnitX.TestFramework,
  MCPServer.Schema.Validator,
  MicrosoftMcp.Tools.LimitedText,
  MicrosoftMcp.Tests.ToolCall;

const
  FullSizeMember = 'full_size';
  NextOffsetMember = 'next_offset';
  Filler = 'a';
  // U+1F600, four bytes in UTF-8 and a surrogate pair in UTF-16.
  Emoji = #$D83D#$DE00;
  EmojiSize = 4;
  PairsPastTheLimit = 10;
  Limit = TLimitedText.DefaultLength;
  SizeOverTheLimit = Limit + 1;
  OffsetMinimumPath = 'properties.offset.minimum';
  MaxLengthMinimumPath = 'properties.max_length.minimum';
  MaxLengthMaximumPath = 'properties.max_length.maximum';
  RequiredMember = 'required';
  OffsetName = 'offset';
  MaxLengthName = 'max_length';
  AdditionalPropertiesMember = 'additionalProperties';
  NextOffsetTypePath = 'properties.next_offset.type';
  IntegerType = 'integer';
  ErrorSeparator = '; ';

{ TLimitedTextCheck }

class function TLimitedTextCheck.CreateTextOverTheLimit: string;
begin
  Result := StringOfChar(Filler, SizeOverTheLimit);
end;

class function TLimitedTextCheck.CreatePairsOverTheLimit: string;
begin
  const PairCount = (Limit div EmojiSize) + PairsPastTheLimit;

  const Builder = TStringBuilder.Create;
  try
    Builder.Append(Filler);
    for var Index := 1 to PairCount do
    begin
      Builder.Append(Emoji);
    end;

    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

class procedure TLimitedTextCheck.AssertTruncated(const Answer: TJSONObject; const TextMember: string);
begin
  const Text = Answer.GetValue<string>(TextMember);
  const IsTruncated = Answer.GetValue<Boolean>(TruncatedMember);
  const FullSize = Answer.GetValue<Int64>(FullSizeMember);
  const NextOffset = Answer.GetValue<Int64>(NextOffsetMember);

  Assert.IsTrue(IsTruncated);
  Assert.AreEqual(Limit, Text.Length);
  Assert.AreEqual<Int64>(SizeOverTheLimit, FullSize);
  Assert.AreEqual<Int64>(Limit, NextOffset);
end;

class procedure TLimitedTextCheck.AssertComplete(const Answer: TJSONObject; const FullSize: Int64);
begin
  const IsTruncated = Answer.GetValue<Boolean>(TruncatedMember);
  const ReportedSize = Answer.GetValue<Int64>(FullSizeMember);
  const NextOffset = Answer.GetValue<Int64>(NextOffsetMember);

  Assert.IsFalse(IsTruncated);
  Assert.AreEqual<Int64>(FullSize, ReportedSize);
  Assert.AreEqual<Int64>(FullSize, NextOffset);
end;

class procedure TLimitedTextCheck.AssertPiecesAreTheText(const Tool: IMCPTool; const Principal, ArgumentsFormat, TextPath, FullText: string);
begin
  const Pieces = TStringBuilder.Create;
  try
    var Offset: Int64 := 0;
    var IsTruncated := True;
    var CallCount := 0;

    while IsTruncated do
    begin
      Inc(CallCount);

      const ArgumentsJson = Format(ArgumentsFormat, [Offset]);
      const CallResult = TToolCall.Run(Tool, Principal, ArgumentsJson);
      try
        const IsError = TToolCall.IsError(CallResult);
        const CallText = CallResult.ToJSON;
        Assert.IsFalse(IsError, CallText);

        const Answer = TToolCall.Structured(CallResult);
        AssertFitsOutputSchema(Tool, Answer);

        const Piece = CallResult.GetValue<string>(TextPath);
        const PieceSize = TEncoding.UTF8.GetByteCount(Piece);
        const NextOffset = Answer.GetValue<Int64>(NextOffsetMember);
        const IsWithinLimit = (PieceSize <= Limit);

        Assert.IsTrue(IsWithinLimit, 'A piece is at most the limit');
        Assert.AreEqual<Int64>(Offset + PieceSize, NextOffset);

        Pieces.Append(Piece);
        Offset      := NextOffset;
        IsTruncated := Answer.GetValue<Boolean>(TruncatedMember);

        // A piece that says more follows and holds no text would keep this loop reading the same offset.
        const IsStuck = (IsTruncated and (PieceSize = 0));
        Assert.IsFalse(IsStuck, 'An answer that says more follows must hold text');
      finally
        CallResult.Free;
      end;
    end;

    const HasSeveralPieces = (CallCount > 1);
    const ReadText = Pieces.ToString;
    const IsTheText = (ReadText = FullText);
    const FullSize = TEncoding.UTF8.GetByteCount(FullText);

    Assert.IsTrue(HasSeveralPieces, 'The text must need more than one answer');
    Assert.IsTrue(IsTheText, 'The pieces read one after the other must be exactly the text');
    Assert.AreEqual<Int64>(FullSize, Offset);
  finally
    Pieces.Free;
  end;
end;

class procedure TLimitedTextCheck.AssertFitsOutputSchema(const Tool: IMCPTool; const Answer: TJSONObject);
begin
  const OutputSchema = Tool.OutputSchema;
  try
    // The published schema leaves additionalProperties open; closing it here also refuses a member the schema lacks.
    const IsOpen = not Assigned(OutputSchema.GetValue(AdditionalPropertiesMember));
    if IsOpen then
      OutputSchema.AddPair(AdditionalPropertiesMember, TJSONBool.Create(False));

    var Errors: TArray<string>;
    const IsValid = TMCPSchemaValidator.TryValidate(OutputSchema, Answer, Errors);
    const ErrorText = string.Join(ErrorSeparator, Errors);

    Assert.IsTrue(IsValid, ErrorText);
  finally
    OutputSchema.Free;
  end;
end;

class procedure TLimitedTextCheck.AssertSchemasDescribeReadingOn(const Tool: IMCPTool);
begin
  const InputSchema = Tool.InputSchema;
  try
    const OffsetMinimum = InputSchema.GetValue<Integer>(OffsetMinimumPath);
    const LengthMinimum = InputSchema.GetValue<Integer>(MaxLengthMinimumPath);
    const LengthMaximum = InputSchema.GetValue<Integer>(MaxLengthMaximumPath);

    Assert.AreEqual(0, OffsetMinimum);
    Assert.AreEqual(TLimitedText.MinimumLength, LengthMinimum);
    Assert.AreEqual(TLimitedText.MaximumBytes, LengthMaximum);
    AssertIsOptional(InputSchema, OffsetName);
    AssertIsOptional(InputSchema, MaxLengthName);
  finally
    InputSchema.Free;
  end;

  const OutputSchema = Tool.OutputSchema;
  try
    const NextOffsetType = OutputSchema.GetValue<string>(NextOffsetTypePath);

    Assert.AreEqual(IntegerType, NextOffsetType);
  finally
    OutputSchema.Free;
  end;
end;

class procedure TLimitedTextCheck.AssertIsOptional(const InputSchema: TJSONObject; const Name: string);
begin
  const Required = InputSchema.GetValue<TJSONArray>(RequiredMember);

  for var RequiredName in Required do
  begin
    Assert.AreNotEqual(Name, RequiredName.Value, 'The input must be optional');
  end;
end;

class procedure TLimitedTextCheck.AssertRefused(const CallResult: TJSONObject; const ExpectedText: string);
begin
  const IsError = TToolCall.IsError(CallResult);
  const CallText = CallResult.ToJSON;
  Assert.IsTrue(IsError, CallText);

  const ErrorText = TToolCall.Text(CallResult);
  Assert.Contains(ErrorText, ExpectedText);
end;

end.
