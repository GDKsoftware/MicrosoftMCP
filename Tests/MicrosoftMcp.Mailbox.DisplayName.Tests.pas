unit MicrosoftMcp.Mailbox.DisplayName.Tests;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TMailboxDisplayNameTests = class
  public
    [Test]
    procedure ValidNames;

    [Test]
    procedure ValidNamesIncludeTheMaximumLength;

    [Test]
    procedure NamesPastTheMaximumLengthAreInvalid;

    [Test]
    procedure NamesWithLineBreaksOrControlCharactersAreInvalid;
  end;

implementation

uses
  System.SysUtils,
  MicrosoftMcp.Mailbox.DisplayName;

{ TMailboxDisplayNameTests }

procedure TMailboxDisplayNameTests.ValidNames;
begin
  Assert.IsTrue(TMailboxDisplayName.IsValid('Sales'), 'plain');
  Assert.IsTrue(TMailboxDisplayName.IsValid('Kees (GDK) & team: sales/support'), 'punctuation');
  Assert.IsTrue(TMailboxDisplayName.IsValid('Priv'#$00E9' Zo'#$00EB), 'diacritics');
  Assert.IsTrue(TMailboxDisplayName.IsValid(#$55B6#$696D), 'another script');
  Assert.IsTrue(TMailboxDisplayName.IsValid(''), 'empty');
end;

procedure TMailboxDisplayNameTests.ValidNamesIncludeTheMaximumLength;
begin
  const Value = StringOfChar('a', TMailboxDisplayName.MaxLength);

  Assert.IsTrue(TMailboxDisplayName.IsValid(Value));
end;

procedure TMailboxDisplayNameTests.NamesPastTheMaximumLengthAreInvalid;
begin
  const Value = StringOfChar('a', TMailboxDisplayName.MaxLength + 1);

  Assert.IsFalse(TMailboxDisplayName.IsValid(Value));
end;

procedure TMailboxDisplayNameTests.NamesWithLineBreaksOrControlCharactersAreInvalid;
begin
  Assert.IsFalse(TMailboxDisplayName.IsValid('Sales'#10'second line'), 'line feed');
  Assert.IsFalse(TMailboxDisplayName.IsValid('Sales'#13#10'second line'), 'carriage return and line feed');
  Assert.IsFalse(TMailboxDisplayName.IsValid('Sales'#9'team'), 'tab');
  Assert.IsFalse(TMailboxDisplayName.IsValid('Sales'#0), 'null character');
  Assert.IsFalse(TMailboxDisplayName.IsValid('Sales'#$0085'team'), 'next line');
  Assert.IsFalse(TMailboxDisplayName.IsValid('Sales'#$2028'team'), 'line separator');
  Assert.IsFalse(TMailboxDisplayName.IsValid('Sales'#$2029'team'), 'paragraph separator');
end;

end.
