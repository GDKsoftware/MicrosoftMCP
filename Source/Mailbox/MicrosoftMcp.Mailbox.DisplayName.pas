unit MicrosoftMcp.Mailbox.DisplayName;

interface

type
  // The name a mailbox is shown under: one line of at most MaxLength characters, without control characters.
  TMailboxDisplayName = class
  private
    class function IsControlOrLineBreak(const Letter: Char): Boolean; static;

  public
    const MaxLength = 100;

    class function IsValid(const Value: string): Boolean; static;
  end;

implementation

uses
  System.SysUtils,
  System.Character;

{ TMailboxDisplayName }

class function TMailboxDisplayName.IsValid(const Value: string): Boolean;
begin
  const IsTooLong = (Value.Length > MaxLength);
  if IsTooLong then
    Exit(False);

  for var Letter in Value do
  begin
    if IsControlOrLineBreak(Letter) then
      Exit(False);
  end;

  Result := True;
end;

class function TMailboxDisplayName.IsControlOrLineBreak(const Letter: Char): Boolean;
begin
  const Category = Letter.GetUnicodeCategory;

  Result := (Category in [TUnicodeCategory.ucControl, TUnicodeCategory.ucLineSeparator, TUnicodeCategory.ucParagraphSeparator]);
end;

end.
