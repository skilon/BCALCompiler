codeunit 85390 "NS AL Compiler"
{
    var
        TokenList: List of [Text];
        TokenTypes: List of [Text];
        CurrentTokenIndex: Integer;
        ErrorMessages: List of [Text];

        // Execution Engine Variables
        Variables: Dictionary of [Text, Text];
        VariableTypes: Dictionary of [Text, Text];
        RecordRefStorage: array[50] of RecordRef;
        RecordRefNames: array[50] of Text;
        RecordRefCount: Integer;
        CodeunitStorage: array[50] of Text;
        CodeunitNames: array[50] of Text;
        CodeunitTypes: array[50] of Text;
        CodeunitCount: Integer;
        Procedures: Dictionary of [Text, Integer];
        CallStack: List of [Text];
        ExecutionIndex: Integer;
        ReturnValue: Text;
        ExecutionOutput: Text;
        CR: Char;
        LF: Char;

    // Event Publishers for Message and Error handling
    [IntegrationEvent(false, false)]
    local procedure OnBeforeShowMessage(MessageText: Text; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterShowMessage(MessageText: Text)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeShowError(ErrorText: Text; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterShowError(ErrorText: Text)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnExecutionOutput(OutputText: Text; OutputType: Text)
    begin
    end;

    // Event Publishers for Codeunit method calls
    [IntegrationEvent(false, false)]
    local procedure OnBeforeExecuteCodeunitMethod(CodeunitId: Text; MethodName: Text; Parameters: List of [Text]; var ReturnValue: Text; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterExecuteCodeunitMethod(CodeunitId: Text; MethodName: Text; Parameters: List of [Text]; ReturnValue: Text)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeEvaluateCodeunitMethod(CodeunitId: Text; MethodName: Text; var ReturnValue: Text; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterEvaluateCodeunitMethod(CodeunitId: Text; MethodName: Text; ReturnValue: Text)
    begin
    end;

    procedure CompileALCode(SourceCode: Text): Boolean
    var
        Success: Boolean;
    begin
        Clear(ErrorMessages);
        Success := true;

        // Phase 1: Lexical Analysis
        if not Tokenize(SourceCode) then
            Success := false;

        // Phase 2: Syntax Analysis (Parsing) - using standalone parser
        if Success then
            if not ParseStandaloneCode() then
                Success := false;

        exit(Success);
    end;

    procedure CompileStandaloneCode(SourceCode: Text): Boolean
    var
        Success: Boolean;
    begin
        Clear(ErrorMessages);
        Success := true;

        // Phase 1: Lexical Analysis
        if not Tokenize(SourceCode) then
            Success := false;

        // Phase 2: Syntax Analysis (Parsing) for standalone code
        if Success then
            if not ParseStandaloneCode() then
                Success := false;

        exit(Success);
    end;

    procedure GetErrors(): Text
    var
        ErrorText: Text;
        ErrorMessage: Text;
    begin
        foreach ErrorMessage in ErrorMessages do
            ErrorText += ErrorMessage + CR + LF;
        ;
        exit(ErrorText);
    end;

    local procedure Tokenize(SourceCode: Text): Boolean
    var
        i: Integer;
        CurrentChar: Char;
        Token: Text;
        InString: Boolean;
        InComment: Boolean;
        LineComment: Boolean;
        BlockComment: Boolean;
        CleanedCode: Text;
    begin
        Clear(TokenList);
        Clear(TokenTypes);
        Token := '';
        InString := false;
        InComment := false;
        LineComment := false;
        BlockComment := false;

        // Clean up HTML entities and special characters
        CleanedCode := CleanSourceCode(SourceCode);

        for i := 1 to StrLen(CleanedCode) do begin
            CurrentChar := CleanedCode[i];

            // Handle comments
            if not InString then begin
                if (i < StrLen(CleanedCode)) and (CurrentChar = '/') and (CleanedCode[i + 1] = '/') then begin
                    LineComment := true;
                    InComment := true;
                    i += 1;
                    continue;
                end;

                if (i < StrLen(CleanedCode)) and (CurrentChar = '/') and (CleanedCode[i + 1] = '*') then begin
                    BlockComment := true;
                    InComment := true;
                    i += 1;
                    continue;
                end;

                if BlockComment and (i < StrLen(CleanedCode)) and (CurrentChar = '*') and (CleanedCode[i + 1] = '/') then begin
                    BlockComment := false;
                    InComment := false;
                    i += 1;
                    continue;
                end;

                if LineComment and (CurrentChar in [10, 13]) then begin
                    LineComment := false;
                    InComment := false;
                end;
            end;

            if InComment then
                continue;

            // Handle strings (both single and double quotes)
            if (CurrentChar = '"') or (CurrentChar = '''') then begin
                if InString then begin
                    Token += CurrentChar;
                    AddToken(Token, 'STRING');
                    Token := '';
                    InString := false;
                end else begin
                    if Token <> '' then begin
                        AddTokenByContent(Token);
                        Token := '';
                    end;
                    Token := CurrentChar;
                    InString := true;
                end;
                continue;
            end;

            if InString then begin
                Token += CurrentChar;
                continue;
            end;

            // Handle whitespace
            if CurrentChar in [' ', 9, 10, 13] then begin
                if Token <> '' then begin
                    AddTokenByContent(Token);
                    Token := '';
                end;
                continue;
            end;

            // Handle operators and punctuation
            if IsOperatorChar(CurrentChar) then begin
                if Token <> '' then begin
                    AddTokenByContent(Token);
                    Token := '';
                end;
                AddOperatorToken(CurrentChar, CleanedCode, i);
                continue;
            end;

            Token += CurrentChar;
        end;

        // Add final token
        if Token <> '' then
            AddTokenByContent(Token);

        exit(ErrorMessages.Count = 0);
    end;

    local procedure CleanSourceCode(SourceCode: Text): Text
    var
        CleanedCode: Text;
    begin
        CleanedCode := SourceCode;

        // Remove HTML entities that shouldn't be in AL code (but don't convert to actual characters)
        CleanedCode := CleanedCode.Replace('&lt;', ' ');
        CleanedCode := CleanedCode.Replace('&gt;', ' ');
        CleanedCode := CleanedCode.Replace('&amp;', ' ');
        CleanedCode := CleanedCode.Replace('&quot;', '"');
        CleanedCode := CleanedCode.Replace('&#39;', '''');
        CleanedCode := CleanedCode.Replace('&nbsp;', ' ');

        // Remove any backslash line break indicators that might have been added
        CleanedCode := CleanedCode.Replace('\', ' ');

        // Clean up any other problematic characters
        CleanedCode := CleanedCode.Replace('"', '"'); // Smart quote to regular quote  
        CleanedCode := CleanedCode.Replace('"', '"'); // Smart quote to regular quote

        exit(CleanedCode);
    end;

    local procedure IsOperatorChar(Ch: Char): Boolean
    begin
        exit(Ch in [';', ':', '.', ',', '(', ')', '[', ']', '{', '}', '+', '-', '*', '/', '=', '<', '>', '!']);
    end;

    local procedure AddOperatorToken(CurrentChar: Char; SourceCode: Text; var Position: Integer)
    var
        Token: Text;
    begin
        Token := CurrentChar;

        // Handle multi-character operators
        if Position < StrLen(SourceCode) then begin
            case CurrentChar of
                ':':
                    if SourceCode[Position + 1] = '=' then begin
                        Token := ':=';
                        Position += 1;
                    end;
                '<':
                    if SourceCode[Position + 1] = '>' then begin
                        Token := '<>';
                        Position += 1;
                    end else
                        if SourceCode[Position + 1] = '=' then begin
                            Token := '<=';
                            Position += 1;
                        end;
                '>':
                    if SourceCode[Position + 1] = '=' then begin
                        Token := '>=';
                        Position += 1;
                    end;
                '.':
                    if SourceCode[Position + 1] = '.' then begin
                        Token := '..';
                        Position += 1;
                    end;
            end;
        end;

        AddToken(Token, GetOperatorType(Token));
    end;

    local procedure GetOperatorType(Token: Text): Text
    begin
        case Token of
            ':=':
                exit('ASSIGN');
            '=', '<>', '<', '>', '<=', '>=':
                exit('COMPARISON');
            '+', '-', '*', '/', 'div', 'mod':
                exit('ARITHMETIC');
            'and', 'or', 'not':
                exit('LOGICAL');
            ';':
                exit('SEMICOLON');
            ':':
                exit('COLON');
            '.':
                exit('DOT');
            '..':
                exit('RANGE');
            ',':
                exit('COMMA');
            '(', ')':
                exit('PARENTHESIS');
            '[', ']':
                exit('BRACKET');
            '{', '}':
                exit('BRACE');
            else
                exit('OPERATOR');
        end;
    end;

    local procedure AddTokenByContent(Token: Text)
    var
        TokenType: Text;
        TokenUpper: Text;
    begin
        TokenUpper := UpperCase(Token);

        // Check if it's a keyword
        if IsKeyword(TokenUpper) then
            TokenType := 'KEYWORD'
        else
            if IsNumber(Token) then
                TokenType := 'NUMBER'
            else
                TokenType := 'IDENTIFIER';

        AddToken(Token, TokenType);
    end;

    local procedure IsKeyword(Token: Text): Boolean
    begin
        exit(Token in ['BEGIN', 'END', 'IF', 'THEN', 'ELSE', 'WHILE', 'DO', 'FOR', 'TO', 'DOWNTO',
            'REPEAT', 'UNTIL', 'CASE', 'OF', 'VAR', 'CONST', 'TYPE', 'PROCEDURE', 'FUNCTION',
            'CODEUNIT', 'TABLE', 'PAGE', 'REPORT', 'QUERY', 'XMLPORT', 'MENUsuite',
            'TRUE', 'FALSE', 'AND', 'OR', 'NOT', 'XOR', 'DIV', 'MOD', 'IN',
            'INTEGER', 'DECIMAL', 'TEXT', 'CODE', 'BOOLEAN', 'DATE', 'TIME', 'DATETIME',
            'OPTION', 'RECORD', 'ARRAY', 'LIST', 'EXIT', 'BREAK', 'QUIT', 'TODAY', 'WORKDATE']);
    end;

    local procedure IsNumber(Token: Text): Boolean
    var
        i: Integer;
        Ch: Char;
        HasDecimalPoint: Boolean;
    begin
        if Token = '' then
            exit(false);

        HasDecimalPoint := false;
        for i := 1 to StrLen(Token) do begin
            Ch := Token[i];
            if Ch = '.' then begin
                if HasDecimalPoint then
                    exit(false);
                HasDecimalPoint := true;
            end else
                if not (Ch in ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9']) then
                    exit(false);
        end;

        exit(true);
    end;

    local procedure AddToken(Token: Text; TokenType: Text)
    begin
        TokenList.Add(Token);
        TokenTypes.Add(TokenType);
    end;


    local procedure ParseStandaloneCode(): Boolean
    var
        Success: Boolean;
    begin
        CurrentTokenIndex := 1;
        Success := true;

        // Parse variable declarations and statements directly without codeunit wrapper
        while (CurrentTokenIndex <= TokenList.Count) and Success do begin
            if IsCurrentToken('KEYWORD', 'VAR') then
                Success := ParseVariableDeclaration()
            else if IsCurrentToken('KEYWORD', 'BEGIN') then begin
                Success := ParseBlock();
                break; // After processing a begin..end block, we're done
            end
            else if IsCurrentToken('IDENTIFIER', '') then
                Success := ParseStatement() // Allow direct statements
            else if IsCurrentToken('KEYWORD', 'IF') or IsCurrentToken('KEYWORD', 'WHILE') or IsCurrentToken('KEYWORD', 'FOR') then
                Success := ParseStatement() // Allow control structures
            else
                ConsumeToken(); // Skip other tokens
        end;

        exit(Success);
    end;

    local procedure ParseVariableDeclaration(): Boolean
    var
        Success: Boolean;
    begin
        Success := true;

        // Expect 'var' keyword
        if not ExpectKeyword('VAR') then
            Success := false;

        // Parse variable list
        while (CurrentTokenIndex <= TokenList.Count) and Success do begin
            if IsCurrentToken('IDENTIFIER', '') then begin
                ConsumeToken(); // variable name

                // Expect colon
                if not ExpectOperator(':') then begin
                    Success := false;
                    break;
                end;

                // Expect type
                if not ExpectType() then begin
                    Success := false;
                    break;
                end;

                // Expect semicolon
                if not ExpectOperator(';') then begin
                    Success := false;
                    break;
                end;
            end else
                break;
        end;

        exit(Success);
    end;


    local procedure ParseBlock(): Boolean
    var
        Success: Boolean;
    begin
        Success := true;

        // Expect 'begin'
        if not ExpectKeyword('BEGIN') then
            Success := false;

        // Parse statements
        if Success then
            Success := ParseStatements();

        // Expect 'end'
        if Success then
            if not ExpectKeyword('END') then
                Success := false;

        exit(Success);
    end;

    local procedure ParseStatements(): Boolean
    var
        Success: Boolean;
    begin
        Success := true;

        while (CurrentTokenIndex <= TokenList.Count) and Success do begin
            if IsCurrentToken('KEYWORD', 'END') then
                break;

            Success := ParseStatement();

            if Success then
                if IsCurrentToken('SEMICOLON', ';') then
                    ConsumeToken();
        end;

        exit(Success);
    end;

    local procedure ParseStatement(): Boolean
    var
        Success: Boolean;
        TokenValue: Text;
    begin
        Success := true;

        if IsCurrentToken('KEYWORD', 'IF') then
            Success := ParseIfStatement()
        else
            if IsCurrentToken('KEYWORD', 'WHILE') then
                Success := ParseWhileStatement()
            else
                if IsCurrentToken('KEYWORD', 'FOR') then
                    Success := ParseForStatement()
                else
                    if IsCurrentToken('KEYWORD', 'REPEAT') then
                        Success := ParseRepeatStatement()
                    else
                        if IsCurrentToken('KEYWORD', 'EXIT') then
                            Success := ParseExitStatement()
                        else
                            if IsCurrentToken('IDENTIFIER', '') then
                                Success := ParseAssignmentOrCall()
                            else begin
                                TokenValue := GetCurrentToken();
                                if TokenValue <> '' then
                                    AddError('Unexpected statement: ' + TokenValue)
                                else
                                    AddError('Unexpected end of input');
                                Success := false;
                            end;

        exit(Success);
    end;

    local procedure ParseIfStatement(): Boolean
    var
        Success: Boolean;
    begin
        Success := true;

        // Expect 'if'
        if not ExpectKeyword('IF') then
            Success := false;

        // Parse condition
        if Success then
            Success := ParseExpression();

        // Expect 'then'
        if Success then
            if not ExpectKeyword('THEN') then
                Success := false;

        // Parse then statement
        if Success then
            Success := ParseStatement();

        // Parse optional else
        if Success and IsCurrentToken('KEYWORD', 'ELSE') then begin
            ConsumeToken(); // consume 'else'
            Success := ParseStatement();
        end;

        exit(Success);
    end;

    local procedure ParseWhileStatement(): Boolean
    var
        Success: Boolean;
    begin
        Success := true;

        // Expect 'while'
        if not ExpectKeyword('WHILE') then
            Success := false;

        // Parse condition
        if Success then
            Success := ParseExpression();

        // Expect 'do'
        if Success then
            if not ExpectKeyword('DO') then
                Success := false;

        // Parse statement
        if Success then
            Success := ParseStatement();

        exit(Success);
    end;

    local procedure ParseForStatement(): Boolean
    var
        Success: Boolean;
    begin
        Success := true;

        // Expect 'for'
        if not ExpectKeyword('FOR') then
            Success := false;

        // Expect variable
        if Success then
            if not ExpectToken('IDENTIFIER') then
                Success := false;

        // Expect ':='
        if Success then
            if not ExpectOperator(':=') then
                Success := false;

        // Parse start expression
        if Success then
            Success := ParseExpression();

        // Expect 'to' or 'downto'
        if Success then begin
            if IsCurrentToken('KEYWORD', 'TO') then
                ConsumeToken()
            else if IsCurrentToken('KEYWORD', 'DOWNTO') then
                ConsumeToken()
            else begin
                AddError('Expected "TO" or "DOWNTO"');
                Success := false;
            end;
        end;

        // Parse end expression
        if Success then
            Success := ParseExpression();

        // Expect 'do'
        if Success then
            if not ExpectKeyword('DO') then
                Success := false;

        // Parse statement
        if Success then
            Success := ParseStatement();

        exit(Success);
    end;

    local procedure ParseExitStatement(): Boolean
    var
        Success: Boolean;
    begin
        Success := true;

        // Expect 'exit'
        if not ExpectKeyword('EXIT') then
            Success := false;

        // Parse optional expression
        if Success and IsCurrentToken('OPERATOR', '(') then begin
            ConsumeToken(); // consume '('
            Success := ParseExpression();
            if Success then
                if not ExpectOperator(')') then
                    Success := false;
        end;

        exit(Success);
    end;

    local procedure ParseRepeatStatement(): Boolean
    var
        Success: Boolean;
    begin
        Success := true;

        // Expect 'repeat'
        if not ExpectKeyword('REPEAT') then
            Success := false;

        // Parse statements until 'until'
        while Success and (CurrentTokenIndex <= TokenList.Count) do begin
            if IsCurrentToken('KEYWORD', 'UNTIL') then
                break;

            // Skip semicolons
            if IsCurrentToken('SEMICOLON', ';') then
                ConsumeToken()
            else
                Success := ParseStatement();
        end;

        // Expect 'until'
        if Success then
            if not ExpectKeyword('UNTIL') then
                Success := false;

        // Parse condition
        if Success then
            Success := ParseExpression();

        exit(Success);
    end;

    local procedure ParseAssignmentOrCall(): Boolean
    var
        Success: Boolean;
    begin
        Success := true;

        // Expect identifier
        if not ExpectToken('IDENTIFIER') then
            Success := false;

        // Handle member access (dot notation)
        if Success then
            Success := ParseMemberAccess();

        // Check if it's an assignment or procedure call
        if Success then
            if IsCurrentToken('ASSIGN', ':=') then begin
                ConsumeToken(); // consume ':='
                Success := ParseExpression();
            end else
                if IsCurrentToken('PARENTHESIS', '(') then
                    Success := ParseProcedureCall()
                else begin
                    // Allow standalone procedure calls without parentheses (like Message)
                    // This is a procedure call without parameters - just consume it
                    Success := true;
                end;

        exit(Success);
    end;

    local procedure ParseMemberAccess(): Boolean
    var
        Success: Boolean;
    begin
        Success := true;

        // Handle dot notation like cust.Findfirst() or cust.Name or cust."Name 2"
        while Success and IsCurrentToken('DOT', '.') do begin
            ConsumeToken(); // consume '.'
            if IsCurrentToken('IDENTIFIER', '') then
                ConsumeToken() // consume member name
            else if IsCurrentToken('STRING', '') then
                ConsumeToken() // consume quoted member name like "Name 2"
            else begin
                AddError('Expected member name after "."');
                Success := false;
            end;
        end;

        exit(Success);
    end;

    local procedure ParseProcedureCall(): Boolean
    var
        Success: Boolean;
    begin
        Success := true;

        // Expect opening parenthesis
        if not ExpectOperator('(') then
            Success := false;

        // Parse arguments
        while (CurrentTokenIndex <= TokenList.Count) and Success do begin
            if IsCurrentToken('PARENTHESIS', ')') then
                break;

            Success := ParseExpression();

            if Success then
                if IsCurrentToken('COMMA', ',') then
                    ConsumeToken()
                else
                    if not IsCurrentToken('PARENTHESIS', ')') then begin
                        AddError('Expected "," or ")" in procedure call');
                        Success := false;
                        break;
                    end;
        end;

        // Expect closing parenthesis
        if Success then
            if not ExpectOperator(')') then
                Success := false;

        exit(Success);
    end;

    local procedure ParseExpression(): Boolean
    var
        Success: Boolean;
    begin
        Success := ParseLogicalExpression();
        exit(Success);
    end;

    local procedure ParseLogicalExpression(): Boolean
    var
        Success: Boolean;
    begin
        Success := ParseComparisonExpression();

        while Success and IsCurrentToken('KEYWORD', 'AND') or IsCurrentToken('KEYWORD', 'OR') do begin
            ConsumeToken(); // consume operator
            Success := ParseComparisonExpression();
        end;

        exit(Success);
    end;

    local procedure ParseComparisonExpression(): Boolean
    var
        Success: Boolean;
    begin
        Success := ParseArithmeticExpression();

        while Success and IsCurrentToken('COMPARISON', '') do begin
            ConsumeToken(); // consume operator
            Success := ParseArithmeticExpression();
        end;

        exit(Success);
    end;

    local procedure ParseArithmeticExpression(): Boolean
    var
        Success: Boolean;
    begin
        Success := ParseTerm();

        while Success and (IsCurrentToken('ARITHMETIC', '+') or IsCurrentToken('ARITHMETIC', '-')) do begin
            ConsumeToken(); // consume operator
            Success := ParseTerm();
        end;

        exit(Success);
    end;

    local procedure ParseTerm(): Boolean
    var
        Success: Boolean;
    begin
        Success := ParseFactor();

        while Success and (IsCurrentToken('ARITHMETIC', '*') or IsCurrentToken('ARITHMETIC', '/') or
            IsCurrentToken('KEYWORD', 'DIV') or IsCurrentToken('KEYWORD', 'MOD')) do begin
            ConsumeToken(); // consume operator
            Success := ParseFactor();
        end;

        exit(Success);
    end;

    local procedure ParseFactor(): Boolean
    var
        Success: Boolean;
    begin
        Success := true;

        if IsCurrentToken('PARENTHESIS', '(') then begin
            ConsumeToken(); // consume '('
            Success := ParseExpression();
            if Success then
                if not ExpectOperator(')') then
                    Success := false;
        end else
            if IsCurrentToken('KEYWORD', 'NOT') then begin
                ConsumeToken(); // consume 'not'
                Success := ParseFactor();
            end else
                if IsCurrentToken('ARITHMETIC', '-') or IsCurrentToken('ARITHMETIC', '+') then begin
                    ConsumeToken(); // consume unary operator
                    Success := ParseFactor();
                end else
                    if IsCurrentToken('NUMBER', '') or IsCurrentToken('STRING', '') or
                        IsCurrentToken('KEYWORD', 'TRUE') or IsCurrentToken('KEYWORD', 'FALSE') or
                        IsCurrentToken('KEYWORD', 'TODAY') or IsCurrentToken('KEYWORD', 'WORKDATE') then
                        ConsumeToken()
                    else if IsCurrentToken('IDENTIFIER', '') then begin
                        ConsumeToken(); // consume identifier
                        Success := ParseMemberAccess(); // handle dot notation

                        // Handle function calls with parentheses in expressions
                        if Success and IsCurrentToken('PARENTHESIS', '(') then
                            Success := ParseProcedureCall();
                    end
                    else begin
                        AddError('Expected number, string, identifier, or boolean value');
                        Success := false;
                    end;

        exit(Success);
    end;

    local procedure ExpectType(): Boolean
    begin
        if IsCurrentToken('KEYWORD', 'INTEGER') or IsCurrentToken('KEYWORD', 'DECIMAL') or
            IsCurrentToken('KEYWORD', 'TEXT') or IsCurrentToken('KEYWORD', 'CODE') or
            IsCurrentToken('KEYWORD', 'BOOLEAN') or IsCurrentToken('KEYWORD', 'DATE') or
            IsCurrentToken('KEYWORD', 'TIME') or IsCurrentToken('KEYWORD', 'DATETIME') or
            IsCurrentToken('KEYWORD', 'OPTION') then begin
            ConsumeToken();
            exit(true);
        end else if IsCurrentToken('KEYWORD', 'RECORD') then begin
            ConsumeToken(); // consume 'Record'
            // Expect table name after Record
            if IsCurrentToken('IDENTIFIER', '') then begin
                ConsumeToken(); // consume table name
                exit(true);
            end else begin
                AddError('Expected table name after Record');
                exit(false);
            end;
        end else if IsCurrentToken('KEYWORD', 'CODEUNIT') then begin
            ConsumeToken(); // consume 'Codeunit'
            // Expect codeunit name/ID after Codeunit
            if IsCurrentToken('IDENTIFIER', '') or IsCurrentToken('NUMBER', '') or IsCurrentToken('STRING', '') then begin
                ConsumeToken(); // consume codeunit identifier
                exit(true);
            end else begin
                AddError('Expected codeunit identifier after Codeunit');
                exit(false);
            end;
        end else if IsCurrentToken('IDENTIFIER', '') then begin
            ConsumeToken();
            exit(true);
        end;

        AddError('Expected type identifier');
        exit(false);
    end;

    local procedure ExpectKeyword(Expected: Text): Boolean
    begin
        if IsCurrentToken('KEYWORD', Expected) then begin
            ConsumeToken();
            exit(true);
        end;

        AddError('Expected keyword "' + Expected + '"');
        exit(false);
    end;

    local procedure ExpectOperator(Expected: Text): Boolean
    var
        ExpectedType: Text;
    begin
        // Determine the correct token type for the expected operator
        case Expected of
            ':':
                ExpectedType := 'COLON';
            ';':
                ExpectedType := 'SEMICOLON';
            '.':
                ExpectedType := 'DOT';
            '..':
                ExpectedType := 'RANGE';
            ',':
                ExpectedType := 'COMMA';
            '(', ')':
                ExpectedType := 'PARENTHESIS';
            '[', ']':
                ExpectedType := 'BRACKET';
            '{', '}':
                ExpectedType := 'BRACE';
            ':=':
                ExpectedType := 'ASSIGN';
            '=', '<>', '<', '>', '<=', '>=':
                ExpectedType := 'COMPARISON';
            '+', '-', '*', '/', 'div', 'mod':
                ExpectedType := 'ARITHMETIC';
            'and', 'or', 'not':
                ExpectedType := 'LOGICAL';
            else
                ExpectedType := 'OPERATOR';
        end;

        if IsCurrentToken(ExpectedType, Expected) then begin
            ConsumeToken();
            exit(true);
        end;

        AddError('Expected operator "' + Expected + '"');
        exit(false);
    end;

    local procedure ExpectToken(Expected: Text): Boolean
    begin
        if IsCurrentToken(Expected, '') then begin
            ConsumeToken();
            exit(true);
        end;

        AddError('Expected ' + Expected);
        exit(false);
    end;

    local procedure IsCurrentToken(TokenType: Text; TokenValue: Text): Boolean
    var
        CurrentTokenType: Text;
        CurrentTokenValue: Text;
    begin
        if CurrentTokenIndex > TokenTypes.Count then
            exit(false);

        TokenTypes.Get(CurrentTokenIndex, CurrentTokenType);

        if TokenType <> CurrentTokenType then
            exit(false);

        if TokenValue = '' then
            exit(true);

        TokenList.Get(CurrentTokenIndex, CurrentTokenValue);
        exit(UpperCase(CurrentTokenValue) = UpperCase(TokenValue));
    end;

    local procedure GetCurrentToken(): Text
    var
        Token: Text;
    begin
        if CurrentTokenIndex <= TokenList.Count then
            TokenList.Get(CurrentTokenIndex, Token);
        exit(Token);
    end;

    local procedure ConsumeToken()
    begin
        CurrentTokenIndex += 1;
    end;

    local procedure AddError(ErrorMsg: Text)
    var
        CurrentToken: Text;
        CurrentType: Text;
        DebugInfo: Text;
    begin
        CurrentToken := GetCurrentToken();
        if CurrentTokenIndex <= TokenTypes.Count then begin
            TokenTypes.Get(CurrentTokenIndex, CurrentType);
            DebugInfo := ' (Token: "' + CurrentToken + '", Type: ' + CurrentType + ')';
        end else begin
            DebugInfo := ' (End of tokens)';
        end;

        ErrorMessages.Add('Error at token ' + Format(CurrentTokenIndex) + ': ' + ErrorMsg + DebugInfo);
    end;

    procedure GetTokens(): Text
    var
        Result: Text;
        i: Integer;
        Token: Text;
        TokenType: Text;
    begin
        Result := 'TOKENS:\';
        for i := 1 to TokenList.Count do begin
            TokenList.Get(i, Token);
            TokenTypes.Get(i, TokenType);
            Result += Format(i) + ': [' + TokenType + '] "' + Token + '"\';
        end;
        exit(Result);
    end;


    procedure ExecuteStandaloneCode(SourceCode: Text): Text
    var
        Success: Boolean;
    begin
        Clear(ExecutionOutput);
        Clear(Variables);
        Clear(VariableTypes);
        Clear(RecordRefStorage);
        Clear(RecordRefNames);
        RecordRefCount := 0;
        Clear(Procedures);
        Clear(CallStack);
        ReturnValue := '';
        CR := 13;
        LF := 10;

        // First compile the standalone code
        Success := CompileStandaloneCode(SourceCode);

        if not Success then
            exit('Compilation failed:\' + GetErrors());

        // Execute the compiled standalone code
        Success := ExecuteStandaloneProgram();

        if not Success then
            exit('Execution failed:\' + GetErrors());

        exit(ExecutionOutput);
    end;


    local procedure ExecuteStandaloneProgram(): Boolean
    var
        Success: Boolean;
    begin
        Success := true;
        CurrentTokenIndex := 1;
        ExecutionIndex := 1;

        // Execute standalone code directly
        while (CurrentTokenIndex <= TokenList.Count) and Success do begin
            if IsCurrentToken('KEYWORD', 'VAR') then
                Success := ProcessVariableDeclaration()
            else if IsCurrentToken('KEYWORD', 'BEGIN') then begin
                Success := ExecuteBlock();
                break; // After processing a begin..end block, we're done
            end
            else if IsCurrentToken('IDENTIFIER', '') then
                Success := ExecuteStatement() // Execute direct statements
            else if IsCurrentToken('KEYWORD', 'IF') or IsCurrentToken('KEYWORD', 'WHILE') or IsCurrentToken('KEYWORD', 'FOR') then
                Success := ExecuteStatement() // Execute control structures
            else
                ConsumeToken(); // Skip other tokens
        end;

        exit(Success);
    end;


    local procedure ProcessVariableDeclaration(): Boolean
    var
        Success: Boolean;
        VarName: Text;
        VarType: Text;
    begin
        Success := true;

        // Skip 'var' keyword
        ConsumeToken();

        while (CurrentTokenIndex <= TokenList.Count) and Success do begin
            if IsCurrentToken('IDENTIFIER', '') then begin
                VarName := GetCurrentToken();
                ConsumeToken(); // variable name

                if IsCurrentToken('COLON', ':') then
                    ConsumeToken(); // skip ':'

                // Handle Record types
                if IsCurrentToken('KEYWORD', 'RECORD') then begin
                    ConsumeToken(); // consume 'Record'
                    if IsCurrentToken('IDENTIFIER', '') then begin
                        VarType := 'Record ' + GetCurrentToken();
                        VariableTypes.Add(VarName, VarType);
                        InitializeRecordVariable(VarName, GetCurrentToken());
                        ConsumeToken(); // consume table name
                    end;
                end else if IsCurrentToken('KEYWORD', 'CODEUNIT') then begin
                    ConsumeToken(); // consume 'Codeunit'
                    if IsCurrentToken('IDENTIFIER', '') or IsCurrentToken('STRING', '') or IsCurrentToken('NUMBER', '') then begin
                        VarType := 'Codeunit ' + GetCurrentToken();
                        VariableTypes.Add(VarName, VarType);
                        InitializeCodeunitVariable(VarName, GetCurrentToken());
                        ConsumeToken(); // consume codeunit identifier
                    end;
                end else if IsCurrentToken('KEYWORD', '') or IsCurrentToken('IDENTIFIER', '') then begin
                    VarType := GetCurrentToken();
                    ConsumeToken(); // variable type

                    VariableTypes.Add(VarName, VarType);
                    Variables.Add(VarName, GetDefaultValue(VarType));
                end;

                if IsCurrentToken('SEMICOLON', ';') then
                    ConsumeToken(); // skip ';'
            end else
                break;
        end;

        exit(Success);
    end;

    local procedure InitializeRecordVariable(VarName: Text; TableName: Text)
    var
        RecRef: RecordRef;
        TableId: Integer;
        FieldRec: Record Field;
    begin
        // Look up table ID from Object table
        FieldRec.SetRange(TableName, TableName);
        if FieldRec.FindFirst() then
            TableId := FieldRec.TableNo
        else begin
            Variables.Add(VarName, 'RecordRef:Unknown');
            ExecutionOutput += 'Warning: Unknown table ' + TableName + ' for variable ' + VarName + CR + LF;
            exit;
        end;

        RecRef.Open(TableId);

        // Store in array
        RecordRefCount += 1;
        if RecordRefCount <= 50 then begin
            RecordRefStorage[RecordRefCount] := RecRef;
            RecordRefNames[RecordRefCount] := VarName;
            Variables.Add(VarName, 'RecordRef:' + TableName);
            ExecutionOutput += 'Initialized Record variable: ' + VarName + ' for table ' + TableName + ' (ID: ' + Format(TableId) + ')' + CR + LF;
            OnExecutionOutput('Initialized Record variable: ' + VarName + ' for table ' + TableName + ' (ID: ' + Format(TableId) + ')', 'INFO');
        end else begin
            ExecutionOutput += 'Error: Too many RecordRef variables (max 50)';
            OnExecutionOutput('Error: Too many RecordRef variables (max 50)', 'ERROR');
        end;
    end;

    local procedure InitializeCodeunitVariable(VarName: Text; CodeunitId: Text)
    begin
        // Store codeunit information
        CodeunitCount += 1;
        if CodeunitCount <= 50 then begin
            CodeunitNames[CodeunitCount] := VarName;
            CodeunitStorage[CodeunitCount] := CodeunitId;
            CodeunitTypes[CodeunitCount] := 'Codeunit';
            Variables.Add(VarName, 'Codeunit:' + CodeunitId);
            ExecutionOutput += 'Initialized Codeunit variable: ' + VarName + ' for codeunit ' + CodeunitId + CR + LF;
            OnExecutionOutput('Initialized Codeunit variable: ' + VarName + ' for codeunit ' + CodeunitId, 'INFO');
        end else begin
            ExecutionOutput += 'Error: Too many Codeunit variables (max 50)';
            OnExecutionOutput('Error: Too many Codeunit variables (max 50)', 'ERROR');
        end;
    end;

    local procedure GetCodeunitByName(VarName: Text): Text
    var
        i: Integer;
    begin
        for i := 1 to CodeunitCount do begin
            if CodeunitNames[i] = VarName then
                exit(CodeunitStorage[i]);
        end;
        exit('');
    end;

    local procedure GetRecordRefByName(VarName: Text; var RecRef: RecordRef): Boolean
    var
        i: Integer;
    begin
        for i := 1 to RecordRefCount do begin
            if RecordRefNames[i] = VarName then begin
                RecRef := RecordRefStorage[i];
                exit(true);
            end;
        end;
        exit(false);
    end;

    local procedure SetRecordRefByName(VarName: Text; RecRef: RecordRef): Boolean
    var
        i: Integer;
    begin
        for i := 1 to RecordRefCount do begin
            if RecordRefNames[i] = VarName then begin
                RecordRefStorage[i] := RecRef;
                exit(true);
            end;
        end;
        exit(false);
    end;

    local procedure GetDefaultValue(DataType: Text): Text
    begin
        case UpperCase(DataType) of
            'INTEGER':
                exit('0');
            'DECIMAL':
                exit('0.0');
            'BOOLEAN':
                exit('FALSE');
            'TEXT', 'CODE':
                exit('');
            'DATE':
                exit('01/01/1900');
            'TIME':
                exit('00:00:00');
            'DATETIME':
                exit('01/01/1900 00:00:00');
            else
                exit('');
        end;
    end;



    local procedure ExecuteBlock(): Boolean
    var
        Success: Boolean;
    begin
        Success := true;

        // Expect 'begin'
        if IsCurrentToken('KEYWORD', 'BEGIN') then
            ConsumeToken();

        // Execute statements
        Success := ExecuteStatements();

        // Expect 'end'
        if IsCurrentToken('KEYWORD', 'END') then
            ConsumeToken();

        exit(Success);
    end;

    local procedure ExecuteStatements(): Boolean
    var
        Success: Boolean;
    begin
        Success := true;

        while (CurrentTokenIndex <= TokenList.Count) and Success do begin
            if IsCurrentToken('KEYWORD', 'END') then
                break;

            Success := ExecuteStatement();

            if IsCurrentToken('SEMICOLON', ';') then
                ConsumeToken();
        end;

        exit(Success);
    end;

    local procedure ExecuteStatement(): Boolean
    var
        Success: Boolean;
    begin
        Success := true;

        if IsCurrentToken('KEYWORD', 'IF') then
            Success := ExecuteIfStatement()
        else if IsCurrentToken('KEYWORD', 'WHILE') then
            Success := ExecuteWhileStatement()
        else if IsCurrentToken('KEYWORD', 'FOR') then
            Success := ExecuteForStatement()
        else if IsCurrentToken('KEYWORD', 'REPEAT') then
            Success := ExecuteRepeatStatement()
        else if IsCurrentToken('KEYWORD', 'EXIT') then
            Success := ExecuteExitStatement()
        else if IsCurrentToken('IDENTIFIER', '') then
            Success := ExecuteAssignmentOrCall()
        else
            ConsumeToken(); // Skip unknown tokens

        exit(Success);
    end;

    local procedure ExecuteIfStatement(): Boolean
    var
        Success: Boolean;
        ConditionResult: Boolean;
    begin
        Success := true;

        // Skip 'if'
        ConsumeToken();

        // Evaluate condition
        ConditionResult := EvaluateCondition();

        // Skip 'then'
        if IsCurrentToken('KEYWORD', 'THEN') then
            ConsumeToken();

        if ConditionResult then begin
            // Execute then statement
            Success := ExecuteStatement();

            // Skip else part if present
            if IsCurrentToken('KEYWORD', 'ELSE') then begin
                ConsumeToken();
                SkipStatement();
            end;
        end else begin
            // Skip then statement
            SkipStatement();

            // Execute else part if present
            if IsCurrentToken('KEYWORD', 'ELSE') then begin
                ConsumeToken();
                Success := ExecuteStatement();
            end;
        end;

        exit(Success);
    end;

    local procedure ExecuteWhileStatement(): Boolean
    var
        Success: Boolean;
        StartIndex: Integer;
        ConditionResult: Boolean;
    begin
        Success := true;
        StartIndex := CurrentTokenIndex;

        repeat
            CurrentTokenIndex := StartIndex;

            // Skip 'while'
            ConsumeToken();

            // Evaluate condition
            ConditionResult := EvaluateCondition();

            // Skip 'do'
            if IsCurrentToken('KEYWORD', 'DO') then
                ConsumeToken();

            if ConditionResult then
                Success := ExecuteStatement()
            else
                break;

        until not Success or not ConditionResult;

        exit(Success);
    end;

    local procedure ExecuteForStatement(): Boolean
    var
        Success: Boolean;
        VarName: Text;
        StartVal: Integer;
        EndVal: Integer;
        CurrentVal: Integer;
        IsDownTo: Boolean;
        LoopStart: Integer;
    begin
        Success := true;

        // Skip 'for'
        ConsumeToken();

        // Get variable name
        VarName := GetCurrentToken();
        ConsumeToken();

        // Skip ':='
        ConsumeToken();

        // Get start value
        StartVal := EvaluateArithmeticExpression();

        // Check for 'to' or 'downto'
        IsDownTo := IsCurrentToken('KEYWORD', 'DOWNTO');
        ConsumeToken(); // Skip 'to' or 'downto'

        // Get end value
        EndVal := EvaluateArithmeticExpression();

        // Skip 'do'
        if IsCurrentToken('KEYWORD', 'DO') then
            ConsumeToken();

        LoopStart := CurrentTokenIndex;

        // Execute loop
        if IsDownTo then begin
            for CurrentVal := StartVal downto EndVal do begin
                Variables.Set(VarName, Format(CurrentVal));
                ExecutionOutput += 'Loop iteration: ' + VarName + ' = ' + Format(CurrentVal) + CR + LF;
                CurrentTokenIndex := LoopStart;
                Success := ExecuteStatement();
                if not Success then
                    break;
            end;
        end else begin
            for CurrentVal := StartVal to EndVal do begin
                Variables.Set(VarName, Format(CurrentVal));
                ExecutionOutput += 'Loop iteration: ' + VarName + ' = ' + Format(CurrentVal) + CR + LF;
                CurrentTokenIndex := LoopStart;
                Success := ExecuteStatement();
                if not Success then
                    break;
            end;
        end;

        exit(Success);
    end;

    local procedure ExecuteRepeatStatement(): Boolean
    var
        Success: Boolean;
        ConditionResult: Boolean;
        LoopStart: Integer;
    begin
        Success := true;

        // Skip 'repeat'
        ConsumeToken();

        repeat
            LoopStart := CurrentTokenIndex;

            // Execute statements until 'until'
            while Success and (CurrentTokenIndex <= TokenList.Count) do begin
                if IsCurrentToken('KEYWORD', 'UNTIL') then
                    break;

                // Skip semicolons
                if IsCurrentToken('SEMICOLON', ';') then
                    ConsumeToken()
                else
                    Success := ExecuteStatement();
            end;

            // Skip 'until'
            if IsCurrentToken('KEYWORD', 'UNTIL') then
                ConsumeToken();

            // Evaluate condition
            ConditionResult := EvaluateCondition();

            // If condition is false, reset to loop start for next iteration
            if not ConditionResult then
                CurrentTokenIndex := LoopStart;

        until ConditionResult or not Success;

        exit(Success);
    end;

    local procedure ExecuteExitStatement(): Boolean
    var
        Success: Boolean;
    begin
        Success := true;

        // Skip 'exit'
        ConsumeToken();

        // Handle optional return value
        if IsCurrentToken('OPERATOR', '(') then begin
            ConsumeToken(); // skip '('
            ReturnValue := EvaluateExpression();
            if IsCurrentToken('OPERATOR', ')') then
                ConsumeToken(); // skip ')'
        end;

        exit(Success);
    end;

    local procedure ExecuteAssignmentOrCall(): Boolean
    var
        Success: Boolean;
        IdentifierName: Text;
        AssignedValue: Text;
        ArgumentValue: Text;
        FullMemberPath: Text;
    begin
        Success := true;

        IdentifierName := GetCurrentToken();
        ConsumeToken();

        // Handle member access (dot notation)
        FullMemberPath := IdentifierName;
        Success := ExecuteMemberAccess(FullMemberPath);

        if IsCurrentToken('ASSIGN', ':=') then begin
            // Assignment - check if it's a field assignment
            ConsumeToken(); // skip ':='
            AssignedValue := EvaluateExpression();

            if FullMemberPath.Contains('.') then begin
                // Field assignment like cust.Name := 'value'
                ExecuteFieldAssignment(FullMemberPath, AssignedValue);
            end else begin
                // Regular variable assignment
                Variables.Set(FullMemberPath, AssignedValue);
                ExecutionOutput += 'Assigned ' + FullMemberPath + ' := ' + AssignedValue + CR + LF;
            end;
        end else if IsCurrentToken('PARENTHESIS', '(') then begin
            // Procedure call with arguments
            ConsumeToken(); // skip '('

            // Handle special procedures like Message and date functions
            if UpperCase(FullMemberPath) = 'MESSAGE' then begin
                ExecuteMessageProcedure();
            end else if UpperCase(FullMemberPath) = 'ERROR' then begin
                ExecuteErrorProcedure();
            end else if FullMemberPath.Contains('.') then begin
                // Check if it's a codeunit method call or record method call
                if IsCodeunitMethodCall(FullMemberPath) then
                    ExecuteCodeunitMethod(FullMemberPath)
                else
                    // Handle record method calls
                    ExecuteRecordMethod(FullMemberPath);
            end else begin
                ExecutionOutput += 'Calling procedure: ' + FullMemberPath + '(';
                // Process arguments
                while (CurrentTokenIndex <= TokenList.Count) and
                      not IsCurrentToken('PARENTHESIS', ')') do begin
                    ArgumentValue := EvaluateExpression();
                    ExecutionOutput += ArgumentValue;
                    if IsCurrentToken('COMMA', ',') then begin
                        ExecutionOutput += ', ';
                        ConsumeToken(); // skip ','
                    end;
                end;
                ExecutionOutput += ')';
            end;

            if IsCurrentToken('PARENTHESIS', ')') then
                ConsumeToken();
        end else begin
            // Standalone procedure call without parentheses (shouldn't happen with Message)
            ExecutionOutput += 'Calling procedure: ' + FullMemberPath + CR + LF;
        end;

        exit(Success);
    end;

    local procedure ExecuteMemberAccess(var FullPath: Text): Boolean
    var
        Success: Boolean;
        MemberName: Text;
    begin
        Success := true;

        // Handle dot notation like cust.Findfirst or cust.Name or cust."Name 2"
        while Success and IsCurrentToken('DOT', '.') do begin
            ConsumeToken(); // consume '.'
            if IsCurrentToken('IDENTIFIER', '') then begin
                MemberName := GetCurrentToken();
                FullPath += '.' + MemberName;
                ConsumeToken(); // consume member name
            end else if IsCurrentToken('STRING', '') then begin
                MemberName := GetCurrentToken();
                // Remove quotes for internal handling
                MemberName := MemberName.Substring(2, StrLen(MemberName) - 2);
                FullPath += '.' + MemberName;
                ConsumeToken(); // consume quoted member name
            end else begin
                Success := false;
            end;
        end;

        exit(Success);
    end;

    local procedure ExecuteRecordMethod(FullMemberPath: Text)
    var
        VarName: Text;
        MethodName: Text;
        DotPos: Integer;
        RecRef: RecordRef;
        FoundRecord: Boolean;
    begin
        // Parse variable.method syntax
        DotPos := FullMemberPath.IndexOf('.');
        if DotPos > 0 then begin
            VarName := FullMemberPath.Substring(1, DotPos - 1);
            MethodName := FullMemberPath.Substring(DotPos + 1);

            // Check if this is a record variable
            if GetRecordRefByName(VarName, RecRef) then begin

                case UpperCase(MethodName) of
                    'FINDFIRST':
                        begin
                            FoundRecord := RecRef.FindFirst();
                            ExecutionOutput += VarName + '.FindFirst(): ' + Format(FoundRecord) + CR + LF;
                            ;
                            if FoundRecord then
                                ExecutionOutput += 'Found record in ' + VarName + CR + LF
                            else
                                ExecutionOutput += 'No records found in ' + VarName + CR + LF;
                        end;
                    'FINDLAST':
                        begin
                            FoundRecord := RecRef.FindLast();
                            ExecutionOutput += VarName + '.FindLast(): ' + Format(FoundRecord) + CR + LF;
                        end;
                    'FINDSET':
                        begin
                            FoundRecord := RecRef.FindSet();
                            ExecutionOutput += VarName + '.FindSet(): ' + Format(FoundRecord) + CR + LF;
                            if FoundRecord then
                                ExecutionOutput += 'Found recordset in ' + VarName + CR + LF;
                        end;
                    'NEXT':
                        begin
                            FoundRecord := (RecRef.Next() <> 0);
                            ExecutionOutput += VarName + '.Next(): ' + Format(FoundRecord) + CR + LF;
                        end;
                    'COUNT':
                        begin
                            ExecutionOutput += VarName + '.Count(): ' + Format(RecRef.Count()) + CR + LF;
                        end;
                    'ISEMPTY':
                        begin
                            ExecutionOutput += VarName + '.IsEmpty(): ' + Format(RecRef.IsEmpty()) + CR + LF;
                        end;
                    'MODIFY':
                        begin
                            ExecuteModifyMethod(VarName, RecRef);
                        end;
                    'INSERT':
                        begin
                            ExecuteInsertMethod(VarName, RecRef);
                        end;
                    'DELETE':
                        begin
                            ExecuteDeleteMethod(VarName, RecRef);
                        end;
                    'VALIDATE':
                        begin
                            ExecuteValidateMethod(VarName, RecRef);
                        end;
                    'SETFILTER':
                        begin
                            ExecuteSetFilterMethod(VarName, RecRef);
                        end;
                    'SETRANGE':
                        begin
                            ExecuteSetRangeMethod(VarName, RecRef);
                        end;
                    else
                        ExecutionOutput += 'Unknown method: ' + FullMemberPath + '()';
                end;

                // Update the RecordRef back to the storage
                SetRecordRefByName(VarName, RecRef);
            end else
                ExecutionOutput += 'Variable ' + VarName + ' is not a Record type';
        end;
    end;

    local procedure ExecuteFieldAssignment(FullMemberPath: Text; Value: Text)
    var
        VarName: Text;
        FieldName: Text;
        DotPos: Integer;
        RecRef: RecordRef;
        FldRef: FieldRef;
    begin
        // Parse variable.field syntax
        DotPos := FullMemberPath.IndexOf('.');
        if DotPos > 0 then begin
            VarName := FullMemberPath.Substring(1, DotPos - 1);
            FieldName := FullMemberPath.Substring(DotPos + 1);

            // Check if this is a record variable
            if GetRecordRefByName(VarName, RecRef) then begin
                // Try to get field by name
                if RecRef.FieldExist(GetFieldNo(RecRef, FieldName)) then begin
                    FldRef := RecRef.Field(GetFieldNo(RecRef, FieldName));

                    // Set field value based on field type
                    case FldRef.Type of
                        FieldType::Text, FieldType::Code:
                            FldRef.Value := Value;
                        FieldType::Integer:
                            begin
                                FldRef.Value := Value;
                            end;
                        FieldType::Decimal:
                            begin
                                FldRef.Value := Value;
                            end;
                        FieldType::Boolean:
                            FldRef.Value := (UpperCase(Value) = 'TRUE');
                        else
                            FldRef.Value := Value; // Default fallback
                    end;

                    ExecutionOutput += 'Assigned ' + FullMemberPath + ' := ' + Value + CR + LF;

                    // Update the RecordRef back to storage
                    SetRecordRefByName(VarName, RecRef);
                end else
                    ExecutionOutput += 'Field ' + FieldName + ' not found in ' + VarName + CR + LF;
            end else
                ExecutionOutput += 'Variable ' + VarName + ' is not a Record type';
        end;
    end;

    local procedure ExecuteModifyMethod(VarName: Text; var RecRef: RecordRef)
    var
        ModifyResult: Boolean;
    begin
        ModifyResult := RecRef.Modify(false); // false = don't run triggers
        ExecutionOutput += VarName + '.Modify(false): ' + Format(ModifyResult) + CR + LF;
        if ModifyResult then
            ExecutionOutput += 'Successfully modified record in ' + VarName + CR + LF
        else
            ExecutionOutput += 'Failed to modify record in ' + VarName + CR + LF;
    end;

    local procedure ExecuteInsertMethod(VarName: Text; var RecRef: RecordRef)
    var
        InsertResult: Boolean;
    begin
        InsertResult := RecRef.Insert(false); // false = don't run triggers
        ExecutionOutput += VarName + '.Insert(false): ' + Format(InsertResult) + CR + LF;
        if InsertResult then
            ExecutionOutput += 'Successfully inserted record in ' + VarName + CR + LF
        else
            ExecutionOutput += 'Failed to insert record in ' + VarName + '\n    ';
    end;

    local procedure ExecuteDeleteMethod(VarName: Text; var RecRef: RecordRef)
    var
        DeleteResult: Boolean;
    begin
        DeleteResult := RecRef.Delete(false); // false = don't run triggers
        ExecutionOutput += VarName + '.Delete(false): ' + Format(DeleteResult) + CR + LF;
        if DeleteResult then
            ExecutionOutput += 'Successfully deleted record in ' + VarName + CR + LF
        else
            ExecutionOutput += 'Failed to delete record in ' + VarName + CR + LF;
    end;

    local procedure ExecuteValidateMethod(VarName: Text; var RecRef: RecordRef)
    var
        FieldName: Text;
        FieldValue: Text;
        FldRef: FieldRef;
    begin
        // Expect two parameters: field name and value
        // Get field name
        FieldName := EvaluateExpression();

        // Skip comma
        if IsCurrentToken('COMMA', ',') then
            ConsumeToken();

        // Get field value
        FieldValue := EvaluateExpression();

        // Execute the validation
        if RecRef.FieldExist(GetFieldNo(RecRef, FieldName)) then begin
            FldRef := RecRef.Field(GetFieldNo(RecRef, FieldName));

            // Set the value (Validate will trigger validation rules)
            case FldRef.Type of
                FieldType::Text, FieldType::Code:
                    FldRef.Value := FieldValue;
                FieldType::Integer:
                    FldRef.Value := FieldValue;
                FieldType::Decimal:
                    FldRef.Value := FieldValue;
                FieldType::Boolean:
                    FldRef.Value := (UpperCase(FieldValue) = 'TRUE');
                FieldType::Date:
                    FldRef.Value := FieldValue;
                else
                    FldRef.Value := FieldValue;
            end;

            ExecutionOutput += VarName + '.Validate("' + FieldName + '", "' + FieldValue + '"): Success' + CR + LF;
        end else
            ExecutionOutput += VarName + '.Validate("' + FieldName + '", "' + FieldValue + '"): Field not found' + CR + LF;
    end;

    local procedure ExecuteSetFilterMethod(VarName: Text; var RecRef: RecordRef)
    var
        FieldName: Text;
        FilterTemplate: Text;
        FilterValue: Text;
        FldRef: FieldRef;
        FieldNo: Integer;
        Parameters: List of [Text];
        ParamValue: Text;
        ParamIndex: Integer;
        PlaceHolder: Text;
    begin
        // Get field name
        FieldName := EvaluateExpression();

        // Skip comma
        if IsCurrentToken('COMMA', ',') then
            ConsumeToken();

        // Get filter template
        FilterTemplate := EvaluateExpression();
        FilterValue := FilterTemplate;

        // Collect additional parameters for substitution
        while IsCurrentToken('COMMA', ',') do begin
            ConsumeToken(); // Skip comma
            ParamValue := EvaluateExpression();
            Parameters.Add(ParamValue);
        end;

        // Perform parameter substitution (%1, %2, %3, etc.)
        ParamIndex := 1;
        foreach ParamValue in Parameters do begin
            PlaceHolder := '%' + Format(ParamIndex);
            if FilterValue.Contains(PlaceHolder) then
                FilterValue := FilterValue.Replace(PlaceHolder, ParamValue);
            ParamIndex += 1;
        end;

        // Execute the SetFilter
        FieldNo := GetFieldNo(RecRef, FieldName);
        if RecRef.FieldExist(FieldNo) then begin
            FldRef := RecRef.Field(FieldNo);
            FldRef.SetFilter(FilterValue);
            ExecutionOutput += VarName + '.SetFilter("' + FieldName + '", "' + FilterValue + '"): Success' + CR + LF;
        end else
            ExecutionOutput += VarName + '.SetFilter("' + FieldName + '", "' + FilterValue + '"): Field not found' + CR + LF;
    end;

    local procedure ExecuteSetRangeMethod(VarName: Text; var RecRef: RecordRef)
    var
        FieldName: Text;
        FromValue: Text;
        ToValue: Text;
        FldRef: FieldRef;
        FieldNo: Integer;
    begin
        // Get field name
        FieldName := EvaluateExpression();

        // Skip comma
        if IsCurrentToken('COMMA', ',') then
            ConsumeToken();

        // Get first value (could be single value or start of range)
        FromValue := EvaluateExpression();

        // Check if there's a third parameter (range filter)
        if IsCurrentToken('COMMA', ',') then begin
            ConsumeToken(); // Skip comma
            ToValue := EvaluateExpression(); // Get the "to" value
            
            // Execute SetRange with two values (creates a range)
            FieldNo := GetFieldNo(RecRef, FieldName);
            if RecRef.FieldExist(FieldNo) then begin
                FldRef := RecRef.Field(FieldNo);
                FldRef.SetRange(FromValue, ToValue);
                ExecutionOutput += VarName + '.SetRange("' + FieldName + '", "' + FromValue + '", "' + ToValue + '"): Success' + CR + LF;
            end else
                ExecutionOutput += VarName + '.SetRange("' + FieldName + '", "' + FromValue + '", "' + ToValue + '"): Field not found' + CR + LF;
        end else begin
            // Execute SetRange with single value
            FieldNo := GetFieldNo(RecRef, FieldName);
            if RecRef.FieldExist(FieldNo) then begin
                FldRef := RecRef.Field(FieldNo);
                FldRef.SetRange(FromValue);
                ExecutionOutput += VarName + '.SetRange("' + FieldName + '", "' + FromValue + '"): Success' + CR + LF;
            end else
                ExecutionOutput += VarName + '.SetRange("' + FieldName + '", "' + FromValue + '"): Field not found' + CR + LF;
        end;
    end;

    local procedure IsCodeunitMethodCall(MemberPath: Text): Boolean
    var
        VarName: Text;
        DotPos: Integer;
    begin
        DotPos := MemberPath.IndexOf('.');
        if DotPos > 0 then begin
            VarName := MemberPath.Substring(1, DotPos - 1);
            exit(GetCodeunitByName(VarName) <> '');
        end;
        exit(false);
    end;

    local procedure ExecuteCodeunitMethod(MemberPath: Text)
    var
        VarName: Text;
        MethodName: Text;
        CodeunitId: Text;
        DotPos: Integer;
        Parameters: List of [Text];
        ParamValue: Text;
    begin
        DotPos := MemberPath.IndexOf('.');
        if DotPos > 0 then begin
            VarName := MemberPath.Substring(1, DotPos - 1);
            MethodName := MemberPath.Substring(DotPos + 1);
            CodeunitId := GetCodeunitByName(VarName);

            if CodeunitId <> '' then begin
                // Collect parameters
                while (CurrentTokenIndex <= TokenList.Count) and
                      not IsCurrentToken('PARENTHESIS', ')') do begin
                    ParamValue := EvaluateExpression();
                    Parameters.Add(ParamValue);
                    if IsCurrentToken('COMMA', ',') then
                        ConsumeToken();
                end;

                // Execute the codeunit method
                ExecuteSpecificCodeunitMethod(CodeunitId, MethodName, Parameters);
            end else
                ExecutionOutput += 'Codeunit variable ' + VarName + ' not found';
        end;

        // Skip closing parenthesis
        if IsCurrentToken('PARENTHESIS', ')') then
            ConsumeToken();
    end;

    local procedure ExecuteSpecificCodeunitMethod(CodeunitId: Text; MethodName: Text; Parameters: List of [Text])
    var
        TestCompiler: Codeunit "NS AL Compiler";
        TenantInfo: Codeunit "Tenant Information";
        UserManagement: Codeunit "User Management";
        EnvironmentInfo: Codeunit "Environment Information";
        Result: Text;
        ReturnValue: Text;
        ParamValue: Text;
        IsHandled: Boolean;
    begin
        // Raise OnBeforeExecuteCodeunitMethod event
        IsHandled := false;
        ReturnValue := '';
        OnBeforeExecuteCodeunitMethod(CodeunitId, MethodName, Parameters, ReturnValue, IsHandled);
        
        if IsHandled then begin
            // Use the return value from the event handler
            if ReturnValue <> '' then begin
                ExecutionOutput += Format(MethodName) + ' result: ' + ReturnValue + CR + LF;
                OnExecutionOutput(Format(MethodName) + ' result: ' + ReturnValue, 'INFO');
            end;
        end else begin
            // Default implementation - call actual Business Central codeunit methods
            case UpperCase(CodeunitId) of
            '85390', '"NS AL COMPILER"':
                case UpperCase(MethodName) of
                    'COMPILEALCODE':
                        if Parameters.Count >= 1 then begin
                            Parameters.Get(1, ParamValue);
                            if TestCompiler.CompileALCode(ParamValue) then begin
                                ExecutionOutput += 'CompileALCode: SUCCESS';
                                OnExecutionOutput('CompileALCode: SUCCESS', 'INFO');
                            end else begin
                                ExecutionOutput += 'CompileALCode: FAILED - ' + TestCompiler.GetErrors() + CR + LF;
                                OnExecutionOutput('CompileALCode: FAILED - ' + TestCompiler.GetErrors(), 'ERROR');
                            end;
                        end;
                    'EXECUTESTANDALONECODE':
                        if Parameters.Count >= 1 then begin
                            Parameters.Get(1, ParamValue);
                            Result := TestCompiler.ExecuteStandaloneCode(ParamValue);
                            ExecutionOutput += 'ExecuteStandaloneCode result: ' + Result + CR + LF;
                            OnExecutionOutput('ExecuteStandaloneCode result: ' + Result, 'INFO');
                        end;
                    'GETERRORS': begin
                        ExecutionOutput += 'GetErrors result: ' + TestCompiler.GetErrors() + CR + LF;
                        OnExecutionOutput('GetErrors result: ' + TestCompiler.GetErrors(), 'INFO');
                    end;
                    'GETTOKENS': begin
                        ExecutionOutput += 'GetTokens result: ' + TestCompiler.GetTokens() + CR + LF;
                        OnExecutionOutput('GetTokens result: ' + TestCompiler.GetTokens(), 'INFO');
                    end;
                    else
                        ExecutionOutput += 'Unknown method ' + MethodName + ' in NS AL Compiler';
                end;
            '"TENANT INFORMATION"':
                case UpperCase(MethodName) of
                    'GETTENANTID':
                        ExecutionOutput += 'GetTenantId result: ' + TenantInfo.GetTenantId() + CR + LF;
                    'GETTENANTDISPLAYNAME':
                        ExecutionOutput += 'GetTenantDisplayName result: ' + TenantInfo.GetTenantDisplayName() + CR + LF;
                    else
                        ExecutionOutput += 'Unknown method ' + MethodName + ' in Tenant Information';
                end;
            '"ENVIRONMENT INFORMATION"':
                case UpperCase(MethodName) of
                    'ISSAAS':
                        ExecutionOutput += 'IsSaaS result: ' + Format(EnvironmentInfo.IsSaaS()) + CR + LF;
                    'ISFINANCIALS':
                        ExecutionOutput += 'IsFinancials result: ' + Format(EnvironmentInfo.IsFinancials()) + CR + LF;
                    else
                        ExecutionOutput += 'Unknown method ' + MethodName + ' in Environment Information';
                end;
            else begin
                // Try to call generic codeunit methods using reflection-style approach
                ExecutionOutput += 'Attempting to call codeunit ' + CodeunitId + '.' + MethodName + ' with ' + Format(Parameters.Count) + ' parameters' + CR + LF;
                OnExecutionOutput('Attempting to call codeunit ' + CodeunitId + '.' + MethodName + ' with ' + Format(Parameters.Count) + ' parameters', 'INFO');
                // Note: For truly generic codeunit calls, you'd need to use Codeunit.Run or similar mechanisms
            end;
            end;
            
            // Set the return value for the after event
            ReturnValue := Result;
        end;
        
        // Raise OnAfterExecuteCodeunitMethod event
        OnAfterExecuteCodeunitMethod(CodeunitId, MethodName, Parameters, ReturnValue);
    end;

    local procedure ExecuteMessageProcedure()
    var
        MessageText: Text;
        Parameters: List of [Text];
        ArgumentValue: Text;
        FormattedMessage: Text;
        IsHandled: Boolean;
    begin
        // Get the message template (first argument)
        MessageText := EvaluateExpression();

        // Collect additional parameters
        while IsCurrentToken('COMMA', ',') do begin
            ConsumeToken(); // skip ','
            ArgumentValue := EvaluateExpression();
            Parameters.Add(ArgumentValue);
        end;

        // Format the message with parameters
        FormattedMessage := FormatMessage(MessageText, Parameters);

        // Raise OnBeforeShowMessage event
        IsHandled := false;
        OnBeforeShowMessage(FormattedMessage, IsHandled);

        // Show actual Message dialog if not handled
        if not IsHandled then
            Message(FormattedMessage);

        // Raise OnAfterShowMessage event
        OnAfterShowMessage(FormattedMessage);

        // Also log to execution output and raise output event
        ExecutionOutput += 'Message Dialog: ' + FormattedMessage + CR + LF;
        OnExecutionOutput('Message Dialog: ' + FormattedMessage, 'MESSAGE');
    end;

    local procedure ExecuteErrorProcedure()
    var
        ErrorText: Text;
        Parameters: List of [Text];
        ArgumentValue: Text;
        FormattedError: Text;
        IsHandled: Boolean;
    begin
        // Get the error template (first argument)
        ErrorText := EvaluateExpression();

        // Collect additional parameters
        while IsCurrentToken('COMMA', ',') do begin
            ConsumeToken(); // skip ','
            ArgumentValue := EvaluateExpression();
            Parameters.Add(ArgumentValue);
        end;

        // Format the error with parameters
        FormattedError := FormatMessage(ErrorText, Parameters);

        // Raise OnBeforeShowError event
        IsHandled := false;
        OnBeforeShowError(FormattedError, IsHandled);

        // Raise OnExecutionOutput event before error (since Error stops execution)
        OnExecutionOutput('Error Dialog: ' + FormattedError, 'ERROR');

        // Show actual Error dialog if not handled
        if not IsHandled then begin
            // Raise OnAfterShowError event (won't normally be reached due to Error)
            OnAfterShowError(FormattedError);
            Error(FormattedError);
        end;

        // Log to execution output if error was handled
        ExecutionOutput += 'Error Dialog (Handled): ' + FormattedError + CR + LF;
    end;

    local procedure FormatMessage(Template: Text; Parameters: List of [Text]): Text
    var
        FormattedText: Text;
        ParamValue: Text;
        ParamIndex: Integer;
        PlaceHolder: Text;
    begin
        FormattedText := Template;
        ParamIndex := 1;

        // Replace %1, %2, %3, etc. with parameter values
        foreach ParamValue in Parameters do begin
            PlaceHolder := '%' + Format(ParamIndex);
            if FormattedText.Contains(PlaceHolder) then
                FormattedText := FormattedText.Replace(PlaceHolder, ParamValue);
            ParamIndex += 1;
        end;

        exit(FormattedText);
    end;

    local procedure EvaluateCondition(): Boolean
    var
        LeftValue: Text;
        RightValue: Text;
        Operator: Text;
        LeftInt: Integer;
        RightInt: Integer;
        Result: Boolean;
    begin
        // Evaluate left side of condition
        LeftValue := EvaluateExpression();

        // Get comparison operator
        if IsCurrentToken('COMPARISON', '=') or IsCurrentToken('COMPARISON', '<>') or
           IsCurrentToken('COMPARISON', '<') or IsCurrentToken('COMPARISON', '>') or
           IsCurrentToken('COMPARISON', '<=') or IsCurrentToken('COMPARISON', '>=') then begin
            Operator := GetCurrentToken();
            ConsumeToken();

            // Evaluate right side of condition
            RightValue := EvaluateExpression();

            // Compare values
            if Evaluate(LeftInt, LeftValue) and Evaluate(RightInt, RightValue) then begin
                case Operator of
                    '=':
                        Result := (LeftInt = RightInt);
                    '<>':
                        Result := (LeftInt <> RightInt);
                    '<':
                        Result := (LeftInt < RightInt);
                    '>':
                        Result := (LeftInt > RightInt);
                    '<=':
                        Result := (LeftInt <= RightInt);
                    '>=':
                        Result := (LeftInt >= RightInt);
                    else
                        Result := false;
                end;
            end else begin
                // String comparison
                case Operator of
                    '=':
                        Result := (LeftValue = RightValue);
                    '<>':
                        Result := (LeftValue <> RightValue);
                    else
                        Result := false;
                end;
            end;
        end else begin
            // Boolean expression without comparison - treat as true if non-empty
            Result := (LeftValue <> '');
        end;

        exit(Result);
    end;

    local procedure EvaluateArithmeticExpression(): Integer
    var
        Result: Integer;
        Value: Text;
    begin
        if IsCurrentToken('NUMBER', '') then begin
            Value := GetCurrentToken();
            Evaluate(Result, Value);
            ConsumeToken();
        end else if IsCurrentToken('IDENTIFIER', '') then begin
            Value := GetCurrentToken();
            if Variables.ContainsKey(Value) then begin
                Variables.Get(Value, Value);
                Evaluate(Result, Value);
            end;
            ConsumeToken();
        end;

        exit(Result);
    end;

    local procedure EvaluateExpression(): Text
    var
        Result: Text;
        FullMemberPath: Text;
    begin
        // Evaluate arithmetic expressions
        Result := EvaluateArithmeticExpr();
        exit(Result);
    end;

    local procedure EvaluateArithmeticExpr(): Text
    var
        LeftValue: Text;
        RightValue: Text;
        Operator: Text;
        LeftInt: Integer;
        RightInt: Integer;
        ResultInt: Integer;
    begin
        LeftValue := EvaluateTerm();

        while IsCurrentToken('ARITHMETIC', '+') or IsCurrentToken('ARITHMETIC', '-') do begin
            Operator := GetCurrentToken();
            ConsumeToken(); // consume operator
            RightValue := EvaluateTerm();

            // Perform arithmetic if both values are integers
            if Evaluate(LeftInt, LeftValue) and Evaluate(RightInt, RightValue) then begin
                case Operator of
                    '+':
                        ResultInt := LeftInt + RightInt;
                    '-':
                        ResultInt := LeftInt - RightInt;
                end;
                LeftValue := Format(ResultInt);
            end else
                LeftValue := LeftValue + Operator + RightValue; // Fallback to string concatenation
        end;

        exit(LeftValue);
    end;

    local procedure EvaluateTerm(): Text
    var
        LeftValue: Text;
        RightValue: Text;
        Operator: Text;
        LeftInt: Integer;
        RightInt: Integer;
        ResultInt: Integer;
    begin
        LeftValue := EvaluateFactor();

        while IsCurrentToken('ARITHMETIC', '*') or IsCurrentToken('ARITHMETIC', '/') or
              IsCurrentToken('KEYWORD', 'DIV') or IsCurrentToken('KEYWORD', 'MOD') do begin
            Operator := GetCurrentToken();
            ConsumeToken(); // consume operator
            RightValue := EvaluateFactor();

            // Perform arithmetic if both values are integers
            if Evaluate(LeftInt, LeftValue) and Evaluate(RightInt, RightValue) then begin
                case UpperCase(Operator) of
                    '*':
                        ResultInt := LeftInt * RightInt;
                    '/':
                        if RightInt <> 0 then
                            ResultInt := LeftInt div RightInt else
                            ResultInt := 0;
                    'DIV':
                        if RightInt <> 0 then
                            ResultInt := LeftInt div RightInt else
                            ResultInt := 0;
                    'MOD':
                        if RightInt <> 0 then
                            ResultInt := LeftInt mod RightInt else
                            ResultInt := 0;
                end;
                LeftValue := Format(ResultInt);
            end else
                LeftValue := LeftValue + Operator + RightValue; // Fallback to string concatenation
        end;

        exit(LeftValue);
    end;

    local procedure EvaluateFactor(): Text
    var
        Result: Text;
        FullMemberPath: Text;
    begin
        if IsCurrentToken('PARENTHESIS', '(') then begin
            ConsumeToken(); // consume '('
            Result := EvaluateArithmeticExpr();
            if IsCurrentToken('PARENTHESIS', ')') then
                ConsumeToken(); // consume ')'
        end else if IsCurrentToken('NUMBER', '') then begin
            Result := GetCurrentToken();
            ConsumeToken();
        end else if IsCurrentToken('STRING', '') then begin
            Result := GetCurrentToken();
            // Remove quotes from string literals
            Result := Result.Substring(2, StrLen(Result) - 2);
            ConsumeToken();
        end else if IsCurrentToken('KEYWORD', 'TODAY') then begin
            ConsumeToken(); // consume 'TODAY'
            if IsCurrentToken('PARENTHESIS', '(') then begin
                ConsumeToken(); // consume '('
                if IsCurrentToken('PARENTHESIS', ')') then begin
                    ConsumeToken(); // consume ')'
                    Result := Format(Today(), 0, 9); // Format as YYYY-MM-DD
                end else begin
                    AddError('Expected ")" for Today function call');
                    Result := '';
                end;
            end else begin
                // Handle Today as keyword (without parentheses)
                Result := Format(Today(), 0, 9);
            end;
        end else if IsCurrentToken('KEYWORD', 'WORKDATE') then begin
            ConsumeToken(); // consume 'WORKDATE'
            if IsCurrentToken('PARENTHESIS', '(') then begin
                ConsumeToken(); // consume '('
                if IsCurrentToken('PARENTHESIS', ')') then begin
                    ConsumeToken(); // consume ')'
                    Result := Format(WorkDate(), 0, 9); // Format as YYYY-MM-DD
                end else begin
                    AddError('Expected ")" for WorkDate function call');
                    Result := '';
                end;
            end else begin
                // Handle WorkDate as keyword (without parentheses)
                Result := Format(WorkDate(), 0, 9);
            end;
        end else if IsCurrentToken('IDENTIFIER', '') then begin
            Result := GetCurrentToken();
            ConsumeToken();

            // Handle member access for field references
            FullMemberPath := Result;
            EvaluateMemberAccess(FullMemberPath);

            // Check if this is a field reference or method call (contains dot)
            if FullMemberPath.Contains('.') then begin
                // Check if it's a method call (has parentheses)
                if IsCurrentToken('PARENTHESIS', '(') then begin
                    // It's a method call - evaluate it
                    if IsCodeunitMethodCall(FullMemberPath) then
                        Result := EvaluateCodeunitMethodCall(FullMemberPath)
                    else
                        Result := EvaluateRecordMethodCall(FullMemberPath);
                end else begin
                    // It's a field access
                    if IsCodeunitMethodCall(FullMemberPath) then
                        Result := EvaluateCodeunitMethodCall(FullMemberPath)
                    else
                        Result := EvaluateFieldAccess(FullMemberPath);
                end;
            end else if Variables.ContainsKey(Result) then
                    Variables.Get(Result, Result);
        end else if IsCurrentToken('KEYWORD', 'TRUE') then begin
            Result := 'TRUE';
            ConsumeToken();
        end else if IsCurrentToken('KEYWORD', 'FALSE') then begin
            Result := 'FALSE';
            ConsumeToken();
        end;

        exit(Result);
    end;

    local procedure EvaluateMemberAccess(var FullPath: Text)
    var
        MemberName: Text;
    begin
        // Handle dot notation like cust.Name or cust."Name 2"
        while IsCurrentToken('DOT', '.') do begin
            ConsumeToken(); // consume '.'
            if IsCurrentToken('IDENTIFIER', '') then begin
                MemberName := GetCurrentToken();
                FullPath += '.' + MemberName;
                ConsumeToken(); // consume member name
            end else if IsCurrentToken('STRING', '') then begin
                MemberName := GetCurrentToken();
                // Remove quotes for internal handling
                MemberName := MemberName.Substring(2, StrLen(MemberName) - 2);
                FullPath += '.' + MemberName;
                ConsumeToken(); // consume quoted member name
            end;
        end;
    end;

    local procedure EvaluateFieldAccess(FullMemberPath: Text): Text
    var
        VarName: Text;
        FieldName: Text;
        DotPos: Integer;
        RecRef: RecordRef;
        FldRef: FieldRef;
        FieldValue: Text;
    begin
        // Parse variable.field syntax
        DotPos := FullMemberPath.IndexOf('.');
        if DotPos > 0 then begin
            VarName := FullMemberPath.Substring(1, DotPos - 1);
            FieldName := FullMemberPath.Substring(DotPos + 1);

            // Check if this is a record variable
            if GetRecordRefByName(VarName, RecRef) then begin

                // Try to get field by name
                if RecRef.FieldExist(GetFieldNo(RecRef, FieldName)) then begin
                    FldRef := RecRef.Field(GetFieldNo(RecRef, FieldName));
                    FieldValue := Format(FldRef.Value);
                    exit(FieldValue);
                end else
                    exit('Field ' + FieldName + ' not found');
            end else
                exit('Variable ' + VarName + ' not found');
        end;

        exit(FullMemberPath);
    end;

    local procedure EvaluateRecordMethodCall(MemberPath: Text): Text
    var
        VarName: Text;
        MethodName: Text;
        DotPos: Integer;
        RecRef: RecordRef;
        FoundRecord: Boolean;
        Result: Text;
    begin
        DotPos := MemberPath.IndexOf('.');
        if DotPos > 0 then begin
            VarName := MemberPath.Substring(1, DotPos - 1);
            MethodName := MemberPath.Substring(DotPos + 1);

            // Check if this is a record variable
            if GetRecordRefByName(VarName, RecRef) then begin
                // Skip opening parenthesis
                if IsCurrentToken('PARENTHESIS', '(') then
                    ConsumeToken();

                // Handle different record methods
                case UpperCase(MethodName) of
                    'FINDFIRST':
                        begin
                            FoundRecord := RecRef.FindFirst();
                            Result := Format(FoundRecord);
                            ExecutionOutput += VarName + '.FindFirst(): ' + Result + CR + LF;
                        end;
                    'FINDLAST':
                        begin
                            FoundRecord := RecRef.FindLast();
                            Result := Format(FoundRecord);
                            ExecutionOutput += VarName + '.FindLast(): ' + Result + CR + LF;
                        end;
                    'FINDSET':
                        begin
                            FoundRecord := RecRef.FindSet();
                            Result := Format(FoundRecord);
                            ExecutionOutput += VarName + '.FindSet(): ' + Result + CR + LF;
                        end;
                    'NEXT':
                        begin
                            Result := Format(RecRef.Next());
                            ExecutionOutput += VarName + '.Next(): ' + Result + CR + LF;
                        end;
                    'COUNT':
                        begin
                            Result := Format(RecRef.Count());
                            ExecutionOutput += VarName + '.Count(): ' + Result + CR + LF;
                        end;
                    'ISEMPTY':
                        begin
                            Result := Format(RecRef.IsEmpty());
                            ExecutionOutput += VarName + '.IsEmpty(): ' + Result + CR + LF;
                        end;
                    else
                        Result := 'Unknown record method: ' + MethodName;
                end;

                // Skip closing parenthesis
                if IsCurrentToken('PARENTHESIS', ')') then
                    ConsumeToken();

                // Update the RecordRef back to storage
                SetRecordRefByName(VarName, RecRef);
            end else
                Result := 'Variable ' + VarName + ' not found';
        end else
            Result := MemberPath;

        exit(Result);
    end;

    local procedure EvaluateCodeunitMethodCall(MemberPath: Text): Text
    var
        VarName: Text;
        MethodName: Text;
        CodeunitId: Text;
        DotPos: Integer;
        Result: Text;
        ReturnValue: Text;
        IsHandled: Boolean;
        TestCompiler: Codeunit "NS AL Compiler";
        TenantInfo: Codeunit "Tenant Information";
        UserManagement: Codeunit "User Management";
        EnvironmentInfo: Codeunit "Environment Information";
    begin
        DotPos := MemberPath.IndexOf('.');
        if DotPos > 0 then begin
            VarName := MemberPath.Substring(1, DotPos - 1);
            MethodName := MemberPath.Substring(DotPos + 1);
            CodeunitId := GetCodeunitByName(VarName);

            if CodeunitId <> '' then begin
                // Raise OnBeforeEvaluateCodeunitMethod event
                IsHandled := false;
                ReturnValue := '';
                OnBeforeEvaluateCodeunitMethod(CodeunitId, MethodName, ReturnValue, IsHandled);
                
                if IsHandled then begin
                    Result := ReturnValue;
                end else begin
                    // Default implementation - call actual Business Central codeunit methods and return their results
                    case UpperCase(CodeunitId) of
                    '"TENANT INFORMATION"':
                        case UpperCase(MethodName) of
                            'GETTENANTID':
                                Result := TenantInfo.GetTenantId();
                            'GETTENANTDISPLAYNAME':
                                Result := TenantInfo.GetTenantDisplayName();
                            else
                                Result := 'Unknown method: ' + MethodName;
                        end;
                    '"USER MANAGEMENT"':
                        case UpperCase(MethodName) of
                            'GETCURRENTUSERID':
                                Result := Format(UserSecurityId());
                            else
                                Result := 'Unknown method: ' + MethodName;
                        end;
                    '"ENVIRONMENT INFORMATION"':
                        case UpperCase(MethodName) of
                            'ISSAAS':
                                Result := Format(EnvironmentInfo.IsSaaS());
                            'ISFINANCIALS':
                                Result := Format(EnvironmentInfo.IsFinancials());
                            else
                                Result := 'Unknown method: ' + MethodName;
                        end;
                    '"NS AL COMPILER"':
                        case UpperCase(MethodName) of
                            'GETERRORS':
                                Result := TestCompiler.GetErrors();
                            'GETTOKENS':
                                Result := TestCompiler.GetTokens();
                            'GETVARIABLES':
                                Result := TestCompiler.GetVariables();
                            else
                                Result := 'Unknown method: ' + MethodName;
                        end;
                    else
                        Result := 'Unsupported codeunit: ' + CodeunitId + '.' + MethodName;
                    end;
                end;
                
                // Raise OnAfterEvaluateCodeunitMethod event
                OnAfterEvaluateCodeunitMethod(CodeunitId, MethodName, Result);
            end else
                Result := 'Codeunit variable ' + VarName + ' not found';
        end else
            Result := MemberPath;

        exit(Result);
    end;

    local procedure GetFieldNo(RecRef: RecordRef; FieldName: Text): Integer
    var
        TableId: Integer;
        FieldRec: Record Field;
        CleanFieldName: Text;
    begin
        TableId := RecRef.Number();
        CleanFieldName := UpperCase(FieldName);

        // Remove quotes if present (for quoted field names like "Name 2")
        if (StrLen(CleanFieldName) >= 2) and
           (CleanFieldName[1] = '"') and
           (CleanFieldName[StrLen(CleanFieldName)] = '"') then
            CleanFieldName := CleanFieldName.Substring(2, StrLen(CleanFieldName) - 2);

        // Look up field in the Field table
        FieldRec.SetRange(TableNo, TableId);
        FieldRec.SetFilter(FieldName, '@' + CleanFieldName); // Case-insensitive search

        if FieldRec.FindFirst() then
            exit(FieldRec."No.")
        else begin
            // Try alternative search by field caption if field name didn't match
            FieldRec.SetRange(FieldName);  // Clear the filter
            FieldRec.SetFilter("Field Caption", '@' + CleanFieldName);

            if FieldRec.FindFirst() then
                exit(FieldRec."No.")
            else begin
                // Log the failed lookup for debugging
                ExecutionOutput += 'Field lookup failed: "' + FieldName + '" in table ' + Format(TableId) + CR + LF;
                ;
                exit(0); // Field not found
            end;
        end;
    end;

    local procedure SkipStatement()
    var
        BraceCount: Integer;
    begin
        BraceCount := 0;

        while CurrentTokenIndex <= TokenList.Count do begin
            if IsCurrentToken('KEYWORD', 'BEGIN') then
                BraceCount += 1
            else if IsCurrentToken('KEYWORD', 'END') then begin
                BraceCount -= 1;
                if BraceCount < 0 then
                    break;
            end else if (BraceCount = 0) and IsCurrentToken('OPERATOR', ';') then begin
                ConsumeToken();
                break;
            end;

            ConsumeToken();
        end;
    end;

    procedure GetExecutionOutput(): Text
    begin
        exit(ExecutionOutput);
    end;

    procedure GetVariables(): Text
    var
        Result: Text;
        Keys: List of [Text];
        thisKey: Text;
        Value: Text;
    begin
        Result := 'VARIABLES:\';
        Keys := Variables.Keys;

        foreach thisKey in Keys do begin
            Variables.Get(thisKey, Value);
            Result += thisKey + ' = ' + Value + CR + LF;
            ;
        end;

        exit(Result);
    end;
}
