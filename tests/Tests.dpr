program TestProject;

{$APPTYPE CONSOLE}

{$IF DEFINED(FPC)}
  {$MODE DELPHI}{$H+}
{$ENDIF}

uses
  {$IF DEFINED(FPC)}
  Classes, SysUtils,
  {$ELSE}
  System.Classes, System.SysUtils,
  {$ENDIF}
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  TestsSchemaValidation in 'TestsSchemaValidation.pas',
  Horse.SchemaValidation in '..\src\Horse.SchemaValidation.pas';

var
  Runner: ITestRunner;
  Results: IRunResults;
  Logger: ITestLogger;
begin
  try
    TDUnitX.CheckCommandLine;

    Runner := TDUnitX.CreateRunner;
    Runner.UseRTTI := True;
    Runner.FailsOnNoAsserts := True;

    Logger := TDUnitXConsoleLogger.Create(True);
    Runner.AddLogger(Logger);

    Results := Runner.Execute;
    if (not Results.AllPassed) then
      System.ExitCode := 1
    else
      System.ExitCode := 0;

    // Fim do teste
  except
    on E: Exception do
    begin
      System.Writeln(E.ClassName, ': ', E.Message);
      System.ExitCode := 1;
    end;
  end;
end.
