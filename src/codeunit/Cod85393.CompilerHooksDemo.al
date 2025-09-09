codeunit 85393 "NS Compiler Hooks Demo"
{
    // Demonstration codeunit showing how to use the compiler's event hooks
    
    procedure RunMessageHookDemo()
    var
        Compiler: Codeunit "NS AL Compiler";
        EventSubscriber: Codeunit "NS Compiler Event Subscriber";
        TestCode: Text;
        Result: Text;
        MessageLog: List of [Text];
        LogEntry: Text;
    begin
        // Clear previous logs
        EventSubscriber.ClearLogs();
        
        // Set up test code with messages
        TestCode := 'begin ' +
                   'Message(''Processing started''); ' +
                   'Message(''Item %1 processed successfully'', ''ITEM001''); ' +
                   'Message(''Processing completed''); ' +
                   'end;';
        
        // Option 1: Run with normal message dialogs
        Message('Running with normal dialogs...');
        Result := Compiler.ExecuteStandaloneCode(TestCode);
        
        // Option 2: Suppress dialogs and collect messages
        Message('Running with suppressed dialogs...');
        EventSubscriber.SetSuppressMessages(true);
        Result := Compiler.ExecuteStandaloneCode(TestCode);
        
        // Show collected messages
        MessageLog := EventSubscriber.GetMessageLog();
        Message('Captured %1 messages:', MessageLog.Count);
        foreach LogEntry in MessageLog do
            Message('Captured: %1', LogEntry);
            
        // Reset
        EventSubscriber.SetSuppressMessages(false);
    end;

    procedure RunCodeunitHookDemo()
    var
        Compiler: Codeunit "NS AL Compiler";
        EventSubscriber: Codeunit "NS Compiler Event Subscriber";
        TestCode: Text;
        Result: Text;
        CallLog: List of [Text];
        LogEntry: Text;
    begin
        // Clear previous logs
        EventSubscriber.ClearLogs();
        
        // Set up test code that calls codeunits
        TestCode := 'var ' +
                   'tenantInfo: Codeunit "Tenant Information"; ' +
                   'customCodeunit: Codeunit "My Custom Codeunit"; ' +
                   'begin ' +
                   'Message(''Tenant ID: %1'', tenantInfo.GetTenantId()); ' +
                   'Message(''Custom Value: %1'', customCodeunit.GetCustomValue()); ' +
                   'end;';
        
        // Option 1: Run without interception (uses default handlers)
        Message('Running without codeunit call interception...');
        EventSubscriber.SetSuppressMessages(true); // Suppress message dialogs for demo
        Result := Compiler.ExecuteStandaloneCode(TestCode);
        
        // Option 2: Run with codeunit call interception
        Message('Running with codeunit call interception...');
        EventSubscriber.SetInterceptCodeunitCalls(true);
        Result := Compiler.ExecuteStandaloneCode(TestCode);
        
        // Show the intercepted calls
        CallLog := EventSubscriber.GetCodeunitCallLog();
        Message('Captured %1 codeunit calls:', CallLog.Count);
        foreach LogEntry in CallLog do
            Message('Call Log: %1', LogEntry);
            
        // Reset
        EventSubscriber.SetInterceptCodeunitCalls(false);
        EventSubscriber.SetSuppressMessages(false);
    end;

    procedure RunErrorHookDemo()
    var
        Compiler: Codeunit "NS AL Compiler";
        EventSubscriber: Codeunit "NS Compiler Event Subscriber";
        TestCode: Text;
        Result: Text;
        ErrorLog: List of [Text];
        LogEntry: Text;
    begin
        // Clear previous logs
        EventSubscriber.ClearLogs();
        
        // Set up test code that will cause an error
        TestCode := 'begin ' +
                   'Message(''About to cause an error''); ' +
                   'Error(''This is a test error with parameter %1'', ''ERROR123''); ' +
                   'end;';
        
        // Run with error suppression (for testing/batch processing)
        Message('Running with error suppression...');
        EventSubscriber.SetSuppressErrors(true);
        EventSubscriber.SetSuppressMessages(true);
        
        Result := Compiler.ExecuteStandaloneCode(TestCode);
        
        // Show captured errors
        ErrorLog := EventSubscriber.GetErrorLog();
        Message('Captured %1 errors:', ErrorLog.Count);
        foreach LogEntry in ErrorLog do
            Message('Captured Error: %1', LogEntry);
            
        // Reset
        EventSubscriber.SetSuppressErrors(false);
        EventSubscriber.SetSuppressMessages(false);
    end;

    procedure RunFullDemo()
    begin
        Message('Starting AL Compiler Event Hooks Demo');
        
        Message('=== Message Hook Demo ===');
        RunMessageHookDemo();
        
        Message('=== Codeunit Hook Demo ===');
        RunCodeunitHookDemo();
        
        Message('=== Error Hook Demo ===');
        RunErrorHookDemo();
        
        Message('Demo completed! Check the event subscriber logs for details.');
    end;
}