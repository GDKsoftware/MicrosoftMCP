unit MicrosoftMcp.Tools.Calendar.Answer;

interface

uses
  MSGraph.Graph.Calendar.Interfaces;

type
  {$SCOPEDENUMS ON}
  TCalendarAnswer = (Accept, Decline, Tentative);
  {$SCOPEDENUMS OFF}

  // The answer to an invitation as calendar_respond and calendar_respond_many take it.
  TCalendarAnswerHelper = record helper for TCalendarAnswer
  public
    // Raises EToolArgumentError for anything other than accept, decline or tentative.
    class function Parse(const Value: string): TCalendarAnswer; static;

    function Text: string;

    // A sent answer reaches the organizer; a decline that is only recorded still gives up the meeting.
    function NeedsConfirmation(const SendResponse: Boolean): Boolean;
    procedure SendTo(const Calendar: ICalendarClient; const EventId: string; const Comment: string; const SendResponse: Boolean);
  end;

implementation

uses
  System.SysUtils,
  MicrosoftMcp.Tools.Exceptions;

resourcestring
  UnknownResponse = 'The parameter "response" must be accept, decline or tentative, not "%s".';
  AcceptText = 'Accept';
  DeclineText = 'Decline';
  TentativeText = 'Tentatively accept';

const
  AcceptValue = 'accept';
  DeclineValue = 'decline';
  TentativeValue = 'tentative';

{ TCalendarAnswerHelper }

class function TCalendarAnswerHelper.Parse(const Value: string): TCalendarAnswer;
begin
  const Normalized = Value.Trim.ToLower;

  if Normalized = AcceptValue then
    Exit(TCalendarAnswer.Accept);
  if Normalized = DeclineValue then
    Exit(TCalendarAnswer.Decline);
  if Normalized = TentativeValue then
    Exit(TCalendarAnswer.Tentative);

  raise EToolArgumentError.CreateFmt(UnknownResponse, [Value]);
end;

function TCalendarAnswerHelper.Text: string;
begin
  case Self of
    TCalendarAnswer.Accept    : Result := AcceptText;
    TCalendarAnswer.Decline   : Result := DeclineText;
    TCalendarAnswer.Tentative : Result := TentativeText;
  else
    raise ENotSupportedException.CreateFmt(UnknownResponse, [IntToStr(Ord(Self))]);
  end;
end;

function TCalendarAnswerHelper.NeedsConfirmation(const SendResponse: Boolean): Boolean;
begin
  const IsDecline = (Self = TCalendarAnswer.Decline);

  Result := (SendResponse or IsDecline);
end;

procedure TCalendarAnswerHelper.SendTo(const Calendar: ICalendarClient; const EventId: string; const Comment: string; const SendResponse: Boolean);
begin
  case Self of
    TCalendarAnswer.Accept    : Calendar.AcceptEvent(EventId, Comment, SendResponse);
    TCalendarAnswer.Decline   : Calendar.DeclineEvent(EventId, Comment, SendResponse);
    TCalendarAnswer.Tentative : Calendar.TentativelyAcceptEvent(EventId, Comment, SendResponse);
  else
    raise ENotSupportedException.CreateFmt(UnknownResponse, [IntToStr(Ord(Self))]);
  end;
end;

end.
