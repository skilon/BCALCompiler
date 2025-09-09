codeunit 85392 "NS Compiler Event Subscriber"
{
    // Example event subscriber codeunit that demonstrates how to handle
    // Message and Error events from the NS AL Compiler
    
    var
        MessageLog: List of [Text];
        ErrorLog: List of [Text];
        OutputLog: List of [Text];
        CodeunitCallLog: List of [Text];
        SuppressMessages: Boolean;
        SuppressErrors: Boolean;
        InterceptCodeunitCalls: Boolean;

    // Subscribe to OnBeforeShowMessage event
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"NS AL Compiler", 'OnBeforeShowMessage', '', false, false)]
    local procedure HandleBeforeShowMessage(MessageText: Text; var IsHandled: Boolean)
    begin
        // Log the message
        MessageLog.Add(MessageText);
        
        // Optionally suppress the message dialog
        if SuppressMessages then
            IsHandled := true; // Prevent the default Message dialog
    end;

    // Subscribe to OnAfterShowMessage event
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"NS AL Compiler", 'OnAfterShowMessage', '', false, false)]
    local procedure HandleAfterShowMessage(MessageText: Text)
    begin
        // Could be used for additional logging or notifications
        // This runs after the message has been shown (or handled)
    end;

    // Subscribe to OnBeforeShowError event
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"NS AL Compiler", 'OnBeforeShowError', '', false, false)]
    local procedure HandleBeforeShowError(ErrorText: Text; var IsHandled: Boolean)
    begin
        // Log the error
        ErrorLog.Add(ErrorText);
        
        // Optionally suppress the error dialog for testing
        if SuppressErrors then begin
            IsHandled := true; // Prevent the default Error dialog
            // Could log to a file or alternative output instead
        end;
    end;

    // Subscribe to OnAfterShowError event
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"NS AL Compiler", 'OnAfterShowError', '', false, false)]
    local procedure HandleAfterShowError(ErrorText: Text)
    begin
        // This would only be called if the error was handled
        // Could be used for error recovery or alternative handling
    end;

    // Subscribe to OnExecutionOutput event
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"NS AL Compiler", 'OnExecutionOutput', '', false, false)]
    local procedure HandleExecutionOutput(OutputText: Text; OutputType: Text)
    begin
        // Log all output with type information
        OutputLog.Add('[' + OutputType + '] ' + OutputText);
        
        // Could route different types to different destinations
        case OutputType of
            'MESSAGE':
                // Handle message outputs
                ;
            'ERROR':
                // Handle error outputs
                ;
            'INFO':
                // Handle informational outputs
                ;
        end;
    end;

    // Subscribe to codeunit method call events
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"NS AL Compiler", 'OnBeforeExecuteCodeunitMethod', '', false, false)]
    local procedure HandleBeforeExecuteCodeunitMethod(CodeunitId: Text; MethodName: Text; Parameters: List of [Text]; var ReturnValue: Text; var IsHandled: Boolean)
    begin
        // Log the codeunit call attempt
        CodeunitCallLog.Add('Execute: ' + CodeunitId + '.' + MethodName + ' with ' + Format(Parameters.Count) + ' parameters');
        
        // Example: Intercept specific codeunit calls
        if InterceptCodeunitCalls then begin
            case UpperCase(CodeunitId) of
                '"MY CUSTOM CODEUNIT"': begin
                    // Handle custom codeunit calls
                    case UpperCase(MethodName) of
                        'GETCUSTOMVALUE':
                            ReturnValue := 'Custom intercepted value';
                        'PROCESSCUSTOM':
                            ReturnValue := 'Processed by event handler';
                        else
                            ReturnValue := 'Unknown method handled by subscriber';
                    end;
                    IsHandled := true;
                end;
                '"SYSTEM MANAGEMENT"': begin
                    // Intercept system calls for testing
                    case UpperCase(MethodName) of
                        'GETDATETIME':
                            ReturnValue := Format(CurrentDateTime);
                        else
                            exit; // Let default handler process it
                    end;
                    IsHandled := true;
                end;
            end;
        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"NS AL Compiler", 'OnAfterExecuteCodeunitMethod', '', false, false)]
    local procedure HandleAfterExecuteCodeunitMethod(CodeunitId: Text; MethodName: Text; Parameters: List of [Text]; ReturnValue: Text)
    begin
        // Log the result
        CodeunitCallLog.Add('Execute Result: ' + CodeunitId + '.' + MethodName + ' returned: ' + ReturnValue);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"NS AL Compiler", 'OnBeforeEvaluateCodeunitMethod', '', false, false)]
    local procedure HandleBeforeEvaluateCodeunitMethod(CodeunitId: Text; MethodName: Text; var ReturnValue: Text; var IsHandled: Boolean)
    begin
        // Log the evaluation attempt
        CodeunitCallLog.Add('Evaluate: ' + CodeunitId + '.' + MethodName);
        
        // Example: Provide custom evaluation results
        if InterceptCodeunitCalls then begin
            case UpperCase(CodeunitId) of
                '"CUSTOM CALCULATION"': begin
                    case UpperCase(MethodName) of
                        'CALCULATE':
                            ReturnValue := '42'; // Always return 42 for testing
                        'GETVERSION':
                            ReturnValue := '1.0.0';
                        else
                            ReturnValue := 'Default custom value';
                    end;
                    IsHandled := true;
                end;
            end;
        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"NS AL Compiler", 'OnAfterEvaluateCodeunitMethod', '', false, false)]
    local procedure HandleAfterEvaluateCodeunitMethod(CodeunitId: Text; MethodName: Text; ReturnValue: Text)
    begin
        // Log the evaluation result
        CodeunitCallLog.Add('Evaluate Result: ' + CodeunitId + '.' + MethodName + ' = ' + ReturnValue);
    end;

    // Public procedures to control behavior
    procedure SetSuppressMessages(Suppress: Boolean)
    begin
        SuppressMessages := Suppress;
    end;

    procedure SetSuppressErrors(Suppress: Boolean)
    begin
        SuppressErrors := Suppress;
    end;

    procedure SetInterceptCodeunitCalls(Intercept: Boolean)
    begin
        InterceptCodeunitCalls := Intercept;
    end;

    procedure GetMessageLog(): List of [Text]
    begin
        exit(MessageLog);
    end;

    procedure GetErrorLog(): List of [Text]
    begin
        exit(ErrorLog);
    end;

    procedure GetOutputLog(): List of [Text]
    begin
        exit(OutputLog);
    end;

    procedure GetCodeunitCallLog(): List of [Text]
    begin
        exit(CodeunitCallLog);
    end;

    procedure ClearLogs()
    begin
        Clear(MessageLog);
        Clear(ErrorLog);
        Clear(OutputLog);
        Clear(CodeunitCallLog);
    end;

    // Example usage procedure
    procedure TestCompilerWithEventHandling()
    var
        Compiler: Codeunit "NS AL Compiler";
        TestCode: Text;
        Result: Text;
        LogEntry: Text;
    begin
        // Clear previous logs
        ClearLogs();
        
        // Set up test code that will trigger messages
        TestCode := 'begin' + 
                   '  Message(''Hello from AL Compiler'');' + 
                   '  Message(''Processing item %1'', ''ABC123'');' + 
                   'end;';
        
        // Optionally suppress messages for batch processing
        SetSuppressMessages(true);
        
        // Execute the code
        Result := Compiler.ExecuteStandaloneCode(TestCode);
        
        // Process the collected logs
        foreach LogEntry in MessageLog do
            // Could write to a file, table, or external system
            ;
            
        // Re-enable messages
        SetSuppressMessages(false);
    end;
    
    // Example usage with codeunit calls
    procedure TestCodeunitCallInterception()
    var
        Compiler: Codeunit "NS AL Compiler";
        TestCode: Text;
        Result: Text;
        LogEntry: Text;
    begin
        // Clear previous logs
        ClearLogs();
        
        // Enable codeunit call interception
        SetInterceptCodeunitCalls(true);
        
        // Set up test code that calls codeunits
        TestCode := 'var' + 
                   '  mycodeunit: Codeunit "My Custom Codeunit";' + 
                   'begin' + 
                   '  Message(''Result: %1'', mycodeunit.GetCustomValue());' + 
                   'end;';
        
        // Execute the code - our event handler will intercept the codeunit call
        Result := Compiler.ExecuteStandaloneCode(TestCode);
        
        // Process the codeunit call logs
        foreach LogEntry in CodeunitCallLog do
            // Log shows intercepted calls and results
            ;
            
        // Disable interception
        SetInterceptCodeunitCalls(false);
    end;
}