unit MicrosoftMcp.Mailbox.Address.Tests;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TMailboxAddressTests = class
  public
    [Test]
    [TestCase('Plain', 'sales@example.com')]
    [TestCase('Subdomain', 'sales@mail.example.co.uk')]
    [TestCase('Uppercase', 'Sales.Team@Example.COM')]
    [TestCase('Plus', 'sales+eu@example.com')]
    [TestCase('Apostrophe', 'o''brien@example.com')]
    [TestCase('Underscore and dash', 'first_last-team@my-company.example')]
    [TestCase('Digits', '2024@example1.com')]
    procedure ValidAddresses(const Value: string);

    [Test]
    procedure ValidAddressesIncludeTheMaximumLengths;

    [Test]
    [TestCase('No separator', 'sales.example.com')]
    [TestCase('Two separators', 'sales@team@example.com')]
    [TestCase('No local part', '@example.com')]
    [TestCase('No domain', 'sales@')]
    [TestCase('Single label', 'sales@localhost')]
    [TestCase('Empty label', 'sales@example..com')]
    [TestCase('Label starts with dash', 'sales@-example.com')]
    [TestCase('Label ends with dash', 'sales@example-.com')]
    [TestCase('Space', 'sales team@example.com')]
    [TestCase('Dots only', '..')]
    [TestCase('Slash in domain', 'sales@example.com/inbox')]
    [TestCase('Underscore in domain', 'sales@my_company.com')]
    procedure InvalidAddresses(const Value: string);

    [Test]
    procedure InvalidAddressesIncludeLineBreaksAndOtherScripts;

    [Test]
    procedure InvalidAddressesIncludeTheLengthsPastTheMaximum;
  end;

implementation

uses
  System.SysUtils,
  MicrosoftMcp.Mailbox.Address;

const
  Domain = '@example.com';
  MaxLocalPartLength = 64;
  MaxLabelLength = 63;

{ TMailboxAddressTests }

procedure TMailboxAddressTests.ValidAddresses(const Value: string);
begin
  Assert.IsTrue(TMailboxAddress.IsValid(Value));
end;

procedure TMailboxAddressTests.ValidAddressesIncludeTheMaximumLengths;
begin
  const LongestLocalPart = StringOfChar('a', MaxLocalPartLength) + Domain;
  const LongestLabel = 'sales@' + StringOfChar('a', MaxLabelLength) + '.com';
  const LongestAddress = 'sales@' + StringOfChar('a', 61) + '.' + StringOfChar('b', 61) + '.' + StringOfChar('c', 61) + '.' + StringOfChar('d', 59) + '.nl';

  Assert.IsTrue(TMailboxAddress.IsValid(LongestLocalPart), 'local part of 64 characters');
  Assert.IsTrue(TMailboxAddress.IsValid(LongestLabel), 'label of 63 characters');
  Assert.AreEqual(TMailboxAddress.MaxLength, LongestAddress.Length);
  Assert.IsTrue(TMailboxAddress.IsValid(LongestAddress), 'address of 254 characters');
end;

procedure TMailboxAddressTests.InvalidAddresses(const Value: string);
begin
  Assert.IsFalse(TMailboxAddress.IsValid(Value));
end;

procedure TMailboxAddressTests.InvalidAddressesIncludeLineBreaksAndOtherScripts;
begin
  Assert.IsFalse(TMailboxAddress.IsValid(''), 'empty');
  Assert.IsFalse(TMailboxAddress.IsValid('sales@example.com'#13#10'X-Other: 1'), 'carriage return and line feed');
  Assert.IsFalse(TMailboxAddress.IsValid('sales'#10'@example.com'), 'line feed in the local part');
  Assert.IsFalse(TMailboxAddress.IsValid('sales@example.com'#0), 'null character');
  Assert.IsFalse(TMailboxAddress.IsValid('s'#$00E4'les@example.com'), 'letter outside ASCII in the local part');
  Assert.IsFalse(TMailboxAddress.IsValid('sales@ex'#$00E4'mple.com'), 'letter outside ASCII in the domain');
end;

procedure TMailboxAddressTests.InvalidAddressesIncludeTheLengthsPastTheMaximum;
begin
  const LocalPartTooLong = StringOfChar('a', MaxLocalPartLength + 1) + Domain;
  const LabelTooLong = 'sales@' + StringOfChar('a', MaxLabelLength + 1) + '.com';
  const AddressTooLong = 'sales@' + StringOfChar('a', 61) + '.' + StringOfChar('b', 61) + '.' + StringOfChar('c', 61) + '.' + StringOfChar('d', 60) + '.nl';

  Assert.IsFalse(TMailboxAddress.IsValid(LocalPartTooLong), 'local part of 65 characters');
  Assert.IsFalse(TMailboxAddress.IsValid(LabelTooLong), 'label of 64 characters');
  Assert.AreEqual(TMailboxAddress.MaxLength + 1, AddressTooLong.Length);
  Assert.IsFalse(TMailboxAddress.IsValid(AddressTooLong), 'address of 255 characters');
end;

end.
