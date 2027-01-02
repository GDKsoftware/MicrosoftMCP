unit MicrosoftMcp.Tools.Mail.DeleteDraft;

interface

uses
  System.JSON,
  MCPServer.Types,
  MSGraph.Graph.Http,
  MicrosoftMcp.Mailbox.Resolver.Interfaces,
  MicrosoftMcp.Tools.Base,
  MicrosoftMcp.Tools.Mail.Types,
  MicrosoftMcp.Tools.Services.Interfaces,
  MicrosoftMcp.Tools.GraphId;

type
  TMailDeleteDraftParams = class(TConfirmableToolParams)
  private
    FDraftId: string;

  public
    [GraphId]
    [SchemaName('draft_id')]
    [SchemaDescription('Id of the draft, from mail_create_draft')]
    property DraftId: string read FDraftId write FDraftId;
  end;

  // Checks that the message is a draft: a DELETE in Graph removes any message for good, while mail_delete moves one
  // to Deleted Items.
  TMailDeleteDraftTool = class(TConfirmedMicrosoftTool<TMailDeleteDraftParams, TMailActionResponse>)
  private
    class procedure GuardIsDraft(const Message: TJSONObject); static;

  protected
    function Summarize(const Params: TMailDeleteDraftParams; const Mailbox: TResolvedMailbox): string; override;
    function Run(const Params: TMailDeleteDraftParams; const Mailbox: TResolvedMailbox; const Graph: TGraphHttpClient): TMailActionResponse; override;

  public
    const ToolName = 'mail_delete_draft';

    constructor Create(const Services: IToolServices);
  end;

implementation

uses
  System.SysUtils,
  MicrosoftMcp.Tools.Exceptions,
  MicrosoftMcp.Tools.Mail.Support;

resourcestring
  ToolDescription = 'Deletes a draft permanently. Any message that is not a draft is refused; use mail_delete for those. ' +
                    'It needs confirmation: the client asks the user, or the first call returns a summary and a confirmation_token.';
  SummaryFormat = 'Delete the draft with subject "%s" to %s from mailbox %s permanently.';
  NotDeleted = 'The draft was not deleted.';
  DeletedStatus = 'deleted';
  NotADraft = 'This message is not a draft, so mail_delete_draft does not delete it. Use mail_delete, which moves it to ' +
              'Deleted Items after the user confirmed.';

const
  IsDraftField = 'isDraft';
  SummaryFields = 'subject,toRecipients,ccRecipients,bccRecipients,isDraft';
  SubjectMember = 'subject';
  ToRecipientsMember = 'toRecipients';
  CcRecipientsMember = 'ccRecipients';
  BccRecipientsMember = 'bccRecipients';

{ TMailDeleteDraftTool }

constructor TMailDeleteDraftTool.Create(const Services: IToolServices);
begin
  inherited Create(Services);

  FName := ToolName;
  FDescription := ToolDescription;
  MarkChanging(True, True);
end;

class procedure TMailDeleteDraftTool.GuardIsDraft(const Message: TJSONObject);
begin
  const IsDraft = Message.GetValue<Boolean>(IsDraftField, False);
  if not IsDraft then
    raise EToolArgumentError.Create(NotADraft);
end;

function TMailDeleteDraftTool.Summarize(const Params: TMailDeleteDraftParams; const Mailbox: TResolvedMailbox): string;
begin
  const Draft = TMailSupport.ReadMessageFields(FServices.GraphClients, Mailbox, Params.DraftId, SummaryFields);
  try
    GuardIsDraft(Draft);

    const ToRecipients = TMailSupport.RecipientsIn(Draft, ToRecipientsMember);
    const CcRecipients = TMailSupport.RecipientsIn(Draft, CcRecipientsMember);
    const BccRecipients = TMailSupport.RecipientsIn(Draft, BccRecipientsMember);
    const Recipients = TMailSupport.RecipientsText(ToRecipients, CcRecipients, BccRecipients);
    const Subject = Draft.GetValue<string>(SubjectMember, '');
    const MailboxLabel = TMailSupport.MailboxLabel(Mailbox);

    Result := Format(SummaryFormat, [Subject, Recipients, MailboxLabel]);
  finally
    Draft.Free;
  end;
end;

function TMailDeleteDraftTool.Run(const Params: TMailDeleteDraftParams; const Mailbox: TResolvedMailbox; const Graph: TGraphHttpClient): TMailActionResponse;
begin
  const Message = TMailSupport.ReadMessageFields(Graph, Params.DraftId, IsDraftField);
  try
    GuardIsDraft(Message);
  finally
    Message.Free;
  end;

  const IsDeleted = TMailSupport.Client(Graph).DeleteDraft(Params.DraftId);
  if not IsDeleted then
    raise EToolError.Create(NotDeleted);

  Result := TMailActionResponse.Done(DeletedStatus);
end;

end.
