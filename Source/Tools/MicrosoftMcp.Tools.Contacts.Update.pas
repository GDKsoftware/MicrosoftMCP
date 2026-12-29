unit MicrosoftMcp.Tools.Contacts.Update;

interface

uses
  MCPServer.Types,
  MSGraph.Graph.Http,
  MicrosoftMcp.Mailbox.Resolver.Interfaces,
  MicrosoftMcp.Tools.Base,
  MicrosoftMcp.Tools.Contacts.Types,
  MicrosoftMcp.Tools.Services.Interfaces,
  MicrosoftMcp.Tools.GraphId;

type
  TContactsUpdateParams = class(TConfirmableToolParams)
  private
    FContactId: string;
    FGivenName: string;
    FSurname: string;
    FEmail: string;
    FPhone: string;
    FCompany: string;
    FJobTitle: string;

  public
    [GraphId]
    [SchemaName('contact_id')]
    [SchemaDescription('Id of the contact, from contacts_search')]
    property ContactId: string read FContactId write FContactId;

    [Optional]
    [SchemaName('given_name')]
    property GivenName: string read FGivenName write FGivenName;

    [Optional]
    property Surname: string read FSurname write FSurname;

    [Optional]
    [SchemaDescription('New e-mail address; changing the address of a contact needs confirmation')]
    property Email: string read FEmail write FEmail;

    [Optional]
    [SchemaDescription('Business phone number')]
    property Phone: string read FPhone write FPhone;

    [Optional]
    [SchemaDescription('Company name')]
    property Company: string read FCompany write FCompany;

    [Optional]
    [SchemaName('job_title')]
    property JobTitle: string read FJobTitle write FJobTitle;
  end;

  // Changing the e-mail address needs confirmation: mail meant for the contact goes to the new address from then on.
  TContactsUpdateTool = class(TConfirmedMicrosoftTool<TContactsUpdateParams, TContactActionResponse>)
  private
    class procedure GuardChanges(const Params: TContactsUpdateParams); static;
    class function OtherChangesText(const Params: TContactsUpdateParams): string; static;
    class function FirstFilled(const Given, Fallback: string): string; static;

  protected
    function NeedsConfirmationIn(const Params: TContactsUpdateParams; const Mailbox: TResolvedMailbox): Boolean; override;
    function Summarize(const Params: TContactsUpdateParams; const Mailbox: TResolvedMailbox): string; override;
    function Run(const Params: TContactsUpdateParams; const Mailbox: TResolvedMailbox; const Graph: TGraphHttpClient): TContactActionResponse; override;

  public
    const ToolName = 'contacts_update';

    constructor Create(const Services: IToolServices);
  end;

implementation

uses
  System.SysUtils,
  MicrosoftMcp.Tools.Exceptions,
  MicrosoftMcp.Tools.Mail.Support,
  MicrosoftMcp.Tools.Contacts.Support;

const
  GivenNameField = 'given_name';
  SurnameField = 'surname';
  PhoneField = 'phone';
  CompanyField = 'company';
  JobTitleField = 'job_title';
  FieldSeparator = ', ';

resourcestring
  ToolDescription = 'Changes fields of a contact. Only the fields that are given change; the others stay as they are. ' +
                    'Changing the e-mail address needs confirmation: the client asks the user, or the first call returns a summary ' +
                    'and a confirmation_token.';
  SummaryFormat = 'Change the e-mail address of the contact %s in mailbox %s to %s.%s';
  OtherChangesFormat = ' It also sets %s.';
  FieldChangeFormat = '%s "%s"';
  NothingToChange = 'Give at least one field to change: given_name, surname, email, phone, company or job_title.';
  UpdatedStatus = 'updated';

{ TContactsUpdateTool }

constructor TContactsUpdateTool.Create(const Services: IToolServices);
begin
  inherited Create(Services);

  FName := ToolName;
  FDescription := ToolDescription;
  MarkChanging(False, False);
end;

function TContactsUpdateTool.NeedsConfirmationIn(const Params: TContactsUpdateParams; const Mailbox: TResolvedMailbox): Boolean;
begin
  GuardChanges(Params);

  const NewEmail = Params.Email.Trim;
  if NewEmail.IsEmpty then
    Exit(False);

  const Current = TContactsSupport.LoadContact(FServices.GraphClients, Mailbox, Params.ContactId);

  Result := not SameText(Current.Email, NewEmail);
end;

function TContactsUpdateTool.Summarize(const Params: TContactsUpdateParams; const Mailbox: TResolvedMailbox): string;
begin
  const Current = TContactsSupport.LoadContact(FServices.GraphClients, Mailbox, Params.ContactId);

  const ContactText = TContactsSupport.ContactText(Current);
  const MailboxLabel = TMailSupport.MailboxLabel(Mailbox);
  const OtherChanges = OtherChangesText(Params);

  Result := Format(SummaryFormat, [ContactText, MailboxLabel, Params.Email.Trim, OtherChanges]);
end;

function TContactsUpdateTool.Run(const Params: TContactsUpdateParams; const Mailbox: TResolvedMailbox; const Graph: TGraphHttpClient): TContactActionResponse;
begin
  GuardChanges(Params);

  const Client = TContactsSupport.Client(Graph);

  var GivenName := Params.GivenName;
  var Surname := Params.Surname;

  // The library names an e-mail address "<given name> <surname>", so a new address without the names would blank that name.
  const HasNewEmail = not Params.Email.Trim.IsEmpty;
  if HasNewEmail then
  begin
    const Current = Client.GetContact(Params.ContactId);
    GivenName := FirstFilled(Params.GivenName, Current.GivenName);
    Surname := FirstFilled(Params.Surname, Current.Surname);
  end;

  const Updated = Client.UpdateContact(Params.ContactId, GivenName, Surname, Params.Email, Params.Phone, Params.Company, Params.JobTitle);

  Result := TContactActionResponse.Done(UpdatedStatus, Params.ContactId, Updated.DisplayName);
end;

class procedure TContactsUpdateTool.GuardChanges(const Params: TContactsUpdateParams);
begin
  const Fields: TArray<string> = [Params.GivenName, Params.Surname, Params.Email, Params.Phone, Params.Company, Params.JobTitle];

  for var Field in Fields do
  begin
    if not Field.Trim.IsEmpty then
      Exit;
  end;

  raise EToolArgumentError.Create(NothingToChange);
end;

class function TContactsUpdateTool.OtherChangesText(const Params: TContactsUpdateParams): string;
begin
  const Names: TArray<string> = [GivenNameField, SurnameField, PhoneField, CompanyField, JobTitleField];
  const Values: TArray<string> = [Params.GivenName, Params.Surname, Params.Phone, Params.Company, Params.JobTitle];

  var Changes: TArray<string> := [];
  for var Index := 0 to High(Names) do
  begin
    if not Values[Index].Trim.IsEmpty then
    begin
      const Change = Format(FieldChangeFormat, [Names[Index], Values[Index]]);
      Changes := Changes + [Change];
    end;
  end;

  Result := '';
  const HasOtherChanges = (Length(Changes) > 0);
  if HasOtherChanges then
    Result := Format(OtherChangesFormat, [string.Join(FieldSeparator, Changes)]);
end;

class function TContactsUpdateTool.FirstFilled(const Given, Fallback: string): string;
begin
  if Given.IsEmpty then
    Result := Fallback
  else
    Result := Given;
end;

end.
