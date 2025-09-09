codeunit 85391 Test
{
    trigger OnRun()
    var
        Compiler: Codeunit "NS AL Compiler";
        TestCode: Text;
        Result: Text;
        Tokens: Text;
        Errors: Text;
    begin
        // Test Today and WorkDate functions with function call syntax
        TestCode := 'var' + '\n' +
                   '  currentDate: Date;' + '\n' +
                   '  workingDate: Date;' + '\n' +
                   'begin' + '\n' +
                   '  currentDate := Today();' + '\n' +
                   '  workingDate := WorkDate();' + '\n' +
                   '  Message(''Today is: %1, WorkDate is: %2'', currentDate, workingDate);' + '\n' +
                   'end;';

        if Compiler.CompileStandaloneCode(TestCode) then begin
            Result := Compiler.ExecuteStandaloneCode(TestCode);
            Message('Today/WorkDate functions SUCCESS!\nResult:\n%1\n\nVariables:\n%2', Result, Compiler.GetVariables());
        end else begin
            Errors := Compiler.GetErrors();
            Tokens := CopyStr(Compiler.GetTokens(), 1, 2000);
            Message('Today/WorkDate functions FAILED!\n\nErrors:\n%1\n\nTokens:\n%2', Errors, Tokens);
        end;
    end;
}
