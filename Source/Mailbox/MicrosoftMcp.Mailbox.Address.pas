unit MicrosoftMcp.Mailbox.Address;

interface

type
  // The e-mail address of a shared mailbox: one '@' between a local part of ASCII letters, digits and the
  // punctuation an address may hold, and a domain of at least two labels of ASCII letters, digits and '-'.
  TMailboxAddress = class
  private
    class function IsLocalPart(const Value: string): Boolean; static;
    class function IsDomain(const Value: string): Boolean; static;
    class function IsDomainLabel(const Value: string): Boolean; static;
    class function IsAsciiLetterOrDigit(const Letter: Char): Boolean; static;

  public
    const MaxLength = 254;

    class function IsValid(const Value: string): Boolean; static;
  end;

implementation

uses
  System.SysUtils;

const
  Separator = '@';
  LabelSeparator = '.';
  Hyphen = '-';
  MaxLocalPartLength = 64;
  MaxLabelLength = 63;
  MinimumLabels = 2;
  LocalPartPunctuation = ['.', '!', '#', '$', '%', '&', '''', '*', '+', '/', '=', '?', '^', '_', '`', '{', '|', '}', '~', '-'];

{ TMailboxAddress }

class function TMailboxAddress.IsValid(const Value: string): Boolean;
begin
  const IsTooLong = (Value.Length > MaxLength);
  if IsTooLong then
    Exit(False);

  const SeparatorPosition = Value.IndexOf(Separator);
  const HasOneSeparator = ((SeparatorPosition >= 0) and (SeparatorPosition = Value.LastIndexOf(Separator)));
  if not HasOneSeparator then
    Exit(False);

  const LocalPart = Value.Substring(0, SeparatorPosition);
  const Domain = Value.Substring(SeparatorPosition + 1);

  Result := (IsLocalPart(LocalPart) and IsDomain(Domain));
end;

class function TMailboxAddress.IsLocalPart(const Value: string): Boolean;
begin
  const HasValidLength = ((Value.Length >= 1) and (Value.Length <= MaxLocalPartLength));
  if not HasValidLength then
    Exit(False);

  for var Letter in Value do
  begin
    const IsAllowed = (IsAsciiLetterOrDigit(Letter) or CharInSet(Letter, LocalPartPunctuation));
    if not IsAllowed then
      Exit(False);
  end;

  Result := True;
end;

class function TMailboxAddress.IsDomain(const Value: string): Boolean;
begin
  const Labels = Value.Split([LabelSeparator]);

  const HasEnoughLabels = (Length(Labels) >= MinimumLabels);
  if not HasEnoughLabels then
    Exit(False);

  for var DomainLabel in Labels do
  begin
    if not IsDomainLabel(DomainLabel) then
      Exit(False);
  end;

  Result := True;
end;

class function TMailboxAddress.IsDomainLabel(const Value: string): Boolean;
begin
  const HasValidLength = ((Value.Length >= 1) and (Value.Length <= MaxLabelLength));
  if not HasValidLength then
    Exit(False);

  const HasHyphenAtEdge = (Value.StartsWith(Hyphen) or Value.EndsWith(Hyphen));
  if HasHyphenAtEdge then
    Exit(False);

  for var Letter in Value do
  begin
    const IsAllowed = (IsAsciiLetterOrDigit(Letter) or (Letter = Hyphen));
    if not IsAllowed then
      Exit(False);
  end;

  Result := True;
end;

class function TMailboxAddress.IsAsciiLetterOrDigit(const Letter: Char): Boolean;
begin
  Result := CharInSet(Letter, ['a'..'z', 'A'..'Z', '0'..'9']);
end;

end.
