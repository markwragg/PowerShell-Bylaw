// Turns Test-Bylaw's diagnostics into what the Problems panel shows (ADR-0061). Nothing here
// depends on VS Code, so it can be tested in Node.

/** A diagnostic as the PowerShell session returns it, from Test-Bylaw. */
export interface BylawDiagnostic {
    severity: 'Error' | 'Warning' | 'Information';
    code: string;
    message: string;
    /** Full path, or empty for a problem with the command's input. */
    file: string;
    /** 1-based; 0 when not known. */
    line: number;
    /** 1-based; 0 when not known. Where the keyword's call starts. */
    column: number;
    keyword: string;
    helpUri: string;
}

/** A diagnostic placed in a file, with 0-based positions, as VS Code counts them. */
export interface PlacedDiagnostic {
    file: string;
    startLine: number;
    startCharacter: number;
    endLine: number;
    endCharacter: number;
    severity: 'Error' | 'Warning' | 'Information';
    code: string;
    message: string;
    helpUri: string;
}

/**
 * Where a diagnostic goes. From its column to the end of the word there, such as a keyword's
 * name; without a column, the line from its first character; without a line, the first line.
 * A diagnostic with no file, such as a problem with -DefinitionScope, goes in the file that was
 * checked.
 */
export function placeDiagnostic(diagnostic: BylawDiagnostic, readLine: (file: string, line: number) => string | undefined, checkedFile: string): PlacedDiagnostic {
    const file = diagnostic.file || checkedFile;
    const line = Math.max(diagnostic.line - 1, 0);
    const text = readLine(file, line) ?? '';
    let start: number;
    let end: number;
    if (diagnostic.line > 0 && diagnostic.column > 0) {
        start = Math.min(diagnostic.column - 1, text.length);
        end = wordEnd(text, start);
    } else {
        start = text.length - text.trimStart().length;
        end = text.length;
    }
    if (end <= start) {
        // Nothing to underline, such as past the end of the line: underline one character.
        end = start + 1;
    }
    return {
        file,
        startLine: line,
        startCharacter: start,
        endLine: line,
        endCharacter: end,
        severity: diagnostic.severity,
        code: diagnostic.code,
        message: cleanMessage(diagnostic.message),
        helpUri: diagnostic.helpUri,
    };
}

/** The end of the word, such as Field or publicNetworkAccess, or the single character, at start. */
export function wordEnd(text: string, start: number): number {
    const word = /[\w.\-[\]*]/;
    let end = start;
    while (end < text.length && word.test(text[end])) {
        end++;
    }
    return end === start ? Math.min(start + 1, text.length) : end;
}

/**
 * A message for the Problems panel, with line endings as VS Code expects. A syntax error's message
 * has PowerShell's picture of each parse error over several lines; the hover shows it all.
 */
export function cleanMessage(message: string): string {
    return message.replace(/\r\n/g, '\n').trimEnd();
}

/** Groups placed diagnostics by file, for a diagnostic collection. */
export function groupByFile(diagnostics: PlacedDiagnostic[]): Map<string, PlacedDiagnostic[]> {
    const byFile = new Map<string, PlacedDiagnostic[]>();
    for (const diagnostic of diagnostics) {
        const list = byFile.get(diagnostic.file) ?? [];
        list.push(diagnostic);
        byFile.set(diagnostic.file, list);
    }
    return byFile;
}
