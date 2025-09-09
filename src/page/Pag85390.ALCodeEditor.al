page 85390 "AL Code Editor"
{
    PageType = Card;
    ApplicationArea = All;
    UsageCategory = Tasks;
    Caption = 'AL Code Editor';

    layout
    {
        area(Content)
        {
            group(CodeEditor)
            {
                Caption = 'MiniAL';

                usercontrol(NoteUserControl; "WebPageViewer")
                {
                    ApplicationArea = All;

                    trigger ControlAddInReady(callbackUrl: Text)
                    begin
                        IsReady := true;
                        FillAddInCode();
                    end;

                    trigger Callback(data: Text)
                    begin
                        CodeText := data;
                    end;
                }
            }

            group(Results1)
            {
                Caption = 'Execution Results';

                usercontrol(ExecutionResultsUC; "WebPageViewer")
                {
                    ApplicationArea = All;

                    trigger ControlAddInReady(callbackUrl: Text)
                    begin
                        IsReady := true;
                        FillAddInResult();
                    end;

                    trigger Callback(data: Text)
                    begin
                    end;
                }
            }
            group(Results)
            {

                field(CompilationResult; CompilationResultText)
                {
                    ApplicationArea = All;
                    Caption = 'Compilation Result';
                    MultiLine = true;
                    Editable = false;
                    ToolTip = 'Shows the result of code compilation.';
                }
                field(ExecutionResult; ExecutionResultText)
                {
                    ApplicationArea = All;
                    Caption = 'Execution Result';
                    MultiLine = true;
                    Editable = false;
                    ToolTip = 'Shows the result of code execution.';
                }
                field(TokensResult; TokensResultText)
                {
                    ApplicationArea = All;
                    Caption = 'Tokens (Debug)';
                    MultiLine = true;
                    Editable = false;
                    ToolTip = 'Shows tokenization for debugging.';
                }
                field(VariablesResult; VariablesResultText)
                {
                    ApplicationArea = All;
                    Caption = 'Variables';
                    MultiLine = true;
                    Editable = false;
                    ToolTip = 'Shows current variable values.';
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(ExecuteStandalone)
            {
                ApplicationArea = All;
                Caption = 'Execute Standalone';
                ToolTip = 'Execute code directly without codeunit structure.';
                Image = Process;

                trigger OnAction()
                begin
                    ExecuteStandaloneCode();
                end;
            }
            action(ClearResult)
            {
                ApplicationArea = All;
                Caption = 'Clear Results';
                ToolTip = 'Clear all result fields.';
                Image = ClearLog;

                trigger OnAction()
                begin
                    ClearResults();
                end;
            }
        }
    }

    var
        ALCompiler: Codeunit "NS AL Compiler";
        CompilationResultText: Text;
        ExecutionResultText: Text;
        TokensResultText: Text;
        VariablesResultText: Text;
        IsReady: Boolean;
        CodeText: Text;

    local procedure GetCompleteCode(): Text
    begin
        exit(CodeText);
    end;


    local procedure ExecuteStandaloneCode()
    var
        SourceCode: Text;
        Result: Text;
    begin
        SourceCode := GetCompleteCode();

        if SourceCode = '' then begin
            ExecutionResultText := 'No code to execute.';
            exit;
        end;

        Result := ALCompiler.ExecuteStandaloneCode(SourceCode);
        ExecutionResultText := Result;

        VariablesResultText := ALCompiler.GetVariables();

        CurrPage.Update();
        FillAddInResult();
    end;

    local procedure ClearResults()
    begin
        CompilationResultText := '';
        ExecutionResultText := '';
        TokensResultText := '';
        VariablesResultText := '';
        CurrPage.Update();
    end;


    local procedure LoadStandaloneSample()
    begin
        CodeText := 'var' + '\' +
                   '    Counter: Integer;' + '\' +
                   '    Message: Text;' + '\' +
                   '    Total: Integer;' + '\' +
                   '' + '\' +
                   'begin' + '\' +
                   '    Counter := 1;' + '\' +
                   '    Message := "Hello Standalone World";' + '\' +
                   '    Total := 0;' + '\' +
                   '    for Counter := 1 to 5 do' + '\' +
                   '        Total := Total + Counter;' + '\' +
                   'end;';

        CurrPage.Update();
        Message('Standalone sample code loaded successfully.');
    end;

    local procedure LoadDatabaseSample()
    begin
        CodeText := 'var' + '\' +
                   '    cust: Record Customer;' + '\' +
                   'begin' + '\' +
                   '    cust.FindFirst();' + '\' +
                   '    cust.Next();' + '\' +
                   '    Message(cust.Name);' + '\' +
                   '    cust."Name 2" := "Test";' + '\' +
                   '    cust.Modify(false);' + '\' +
                   'end;';

        CurrPage.Update();
        Message('Database sample code loaded successfully.');
    end;


    local procedure FillAddInCode()
    begin
        CurrPage.NoteUserControl.SetContent(StrSubstNo('<textarea Id="TextArea" maxlength="%2" style="width:100%;height:400px;resize: none; font-family:Segoe UI Segoe WP, Segoe, device-segoe, Tahoma, Helvetica, Arial, sans-serif; font-size: 12pt;" OnChange="window.parent.WebPageViewerHelper.TriggerCallback(document.getElementById(''TextArea'').value)">%1</textarea>', CodeText, 4096));
    end;

    local procedure FillAddInResult()
    begin
        CurrPage.ExecutionResultsUC.SetContent(StrSubstNo('<textarea Id="TextArea" maxlength="%2" style="width:100%;height:100%;resize: none; font-family:Segoe UI Segoe WP, Segoe, device-segoe, Tahoma, Helvetica, Arial, sans-serif; font-size: 12pt;" OnChange="window.parent.WebPageViewerHelper.TriggerCallback(document.getElementById(''TextArea'').value)">%1</textarea>', ExecutionResultText, 2048));
    end;


}
