program MicrosoftMcp.Tests;

{$APPTYPE CONSOLE}
{$STRONGLINKTYPES ON}

uses
  System.SysUtils,
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  DUnitX.Loggers.XML.NUnit,
  MicrosoftMcp.Server.Settings.Tests in 'MicrosoftMcp.Server.Settings.Tests.pas',
  MicrosoftMcp.Server.Composition.Tests in 'MicrosoftMcp.Server.Composition.Tests.pas',
  MicrosoftMcp.Server.Maintenance.Tests in 'MicrosoftMcp.Server.Maintenance.Tests.pas',
  MicrosoftMcp.Mailbox.Slug.Tests in 'MicrosoftMcp.Mailbox.Slug.Tests.pas',
  MicrosoftMcp.Mailbox.Address.Tests in 'MicrosoftMcp.Mailbox.Address.Tests.pas',
  MicrosoftMcp.Mailbox.DisplayName.Tests in 'MicrosoftMcp.Mailbox.DisplayName.Tests.pas',
  MicrosoftMcp.Mailbox.Store.Contract.Tests in 'MicrosoftMcp.Mailbox.Store.Contract.Tests.pas',
  MicrosoftMcp.Mailbox.Store.Memory.Tests in 'MicrosoftMcp.Mailbox.Store.Memory.Tests.pas',
  MicrosoftMcp.Tests.Postgres in 'MicrosoftMcp.Tests.Postgres.pas',
  MicrosoftMcp.Mailbox.Store.FireDAC.Tests in 'MicrosoftMcp.Mailbox.Store.FireDAC.Tests.pas',
  MicrosoftMcp.Fakes.UpstreamAccounts in 'MicrosoftMcp.Fakes.UpstreamAccounts.pas',
  MicrosoftMcp.Fakes.GraphTransport in 'MicrosoftMcp.Fakes.GraphTransport.pas',
  MicrosoftMcp.Mailbox.Resolver.Tests in 'MicrosoftMcp.Mailbox.Resolver.Tests.pas',
  MicrosoftMcp.Graph.Errors.Tests in 'MicrosoftMcp.Graph.Errors.Tests.pas',
  MicrosoftMcp.Graph.Transport.Raising.Tests in 'MicrosoftMcp.Graph.Transport.Raising.Tests.pas',
  MicrosoftMcp.Fakes.Clock in 'MicrosoftMcp.Fakes.Clock.pas',
  MicrosoftMcp.Tests.ToolCall in 'MicrosoftMcp.Tests.ToolCall.pas',
  MicrosoftMcp.Confirm.Memory.Tests in 'MicrosoftMcp.Confirm.Memory.Tests.pas',
  MicrosoftMcp.Tools.Base.Tests in 'MicrosoftMcp.Tools.Base.Tests.pas',
  MicrosoftMcp.Tools.Confirmation.Tests in 'MicrosoftMcp.Tools.Confirmation.Tests.pas',
  MicrosoftMcp.Tools.Mailbox.Tests in 'MicrosoftMcp.Tools.Mailbox.Tests.pas',
  MicrosoftMcp.Tools.Mail.Tests in 'MicrosoftMcp.Tools.Mail.Tests.pas',
  MicrosoftMcp.Tools.Calendar.Tests in 'MicrosoftMcp.Tools.Calendar.Tests.pas',
  MicrosoftMcp.Tools.Contacts.Tests in 'MicrosoftMcp.Tools.Contacts.Tests.pas',
  MicrosoftMcp.Tests.LimitedText in 'MicrosoftMcp.Tests.LimitedText.pas',
  MicrosoftMcp.Tools.LimitedText.Tests in 'MicrosoftMcp.Tools.LimitedText.Tests.pas',
  MicrosoftMcp.Tools.Files.Tests in 'MicrosoftMcp.Tools.Files.Tests.pas';

begin
  ReportMemoryLeaksOnShutdown := True;
  try
    TDUnitX.CheckCommandLine;

    const Runner = TDUnitX.CreateRunner;
    Runner.UseRTTI := True;
    Runner.FailsOnNoAsserts := True;
    Runner.AddLogger(TDUnitXConsoleLogger.Create(True));

    const HasXmlOutput = not TDUnitX.Options.XMLOutputFile.IsEmpty;
    if HasXmlOutput then
      Runner.AddLogger(TDUnitXXMLNUnitFileLogger.Create(TDUnitX.Options.XMLOutputFile));

    const Results = Runner.Execute;
    if not Results.AllPassed then
      System.ExitCode := EXIT_ERRORS;
  except
    on E: Exception do
    begin
      Writeln(Format('%s: %s', [E.ClassName, E.Message]));
      System.ExitCode := EXIT_ERRORS;
    end;
  end;
end.
