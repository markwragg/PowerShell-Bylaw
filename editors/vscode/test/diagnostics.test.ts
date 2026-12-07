import * as assert from 'assert';
import { BylawDiagnostic, cleanMessage, groupByFile, placeDiagnostic, wordEnd } from '../src/diagnostics';

function diagnostic(overrides: Partial<BylawDiagnostic>): BylawDiagnostic {
    return {
        severity: 'Error',
        code: 'BYL2001',
        message: 'A message.',
        file: '/p/a.bylaw.ps1',
        line: 5,
        column: 13,
        keyword: 'Field',
        helpUri: 'https://bylaw.cloud/0.12/reference/Diagnostics-BYL2xxx/#byl2001',
        ...overrides,
    };
}

const lines: Record<string, string[]> = {
    '/p/a.bylaw.ps1': [
        "Policy 'a' {",
        "    Properties @{ DisplayName = 'A' }",
        "    Resource 'Microsoft.Storage/storageAccounts' {",
        "        Require 'r' {",
        "            Field publicNetworkAccez | Must -Be 'Disabled'",
        '        }',
        '    }',
        '}',
    ],
};
const readLine = (file: string, line: number) => lines[file]?.[line];

describe('placeDiagnostic', () => {
    it('underlines the keyword at the diagnostic\'s column, on its line, counting from 0', () => {
        const placed = placeDiagnostic(diagnostic({}), readLine, '/p/a.bylaw.ps1');
        assert.deepStrictEqual([placed.startLine, placed.startCharacter, placed.endLine, placed.endCharacter], [4, 12, 4, 17]);
        assert.strictEqual(lines['/p/a.bylaw.ps1'][4].substring(placed.startCharacter, placed.endCharacter), 'Field');
    });

    it('underlines the line from its first character when there is no column', () => {
        const placed = placeDiagnostic(diagnostic({ line: 1, column: 0 }), readLine, '/p/a.bylaw.ps1');
        assert.deepStrictEqual([placed.startLine, placed.startCharacter, placed.endCharacter], [0, 0, 12]);
        const indented = placeDiagnostic(diagnostic({ line: 2, column: 0 }), readLine, '/p/a.bylaw.ps1');
        assert.strictEqual(indented.startCharacter, 4);
    });

    it('puts a diagnostic with no line on the first line', () => {
        const placed = placeDiagnostic(diagnostic({ line: 0, column: 0 }), readLine, '/p/a.bylaw.ps1');
        assert.strictEqual(placed.startLine, 0);
    });

    it('puts a diagnostic with no file in the file that was checked', () => {
        const placed = placeDiagnostic(diagnostic({ file: '', line: 0, column: 0, code: 'BYL5006' }), readLine, '/p/a.bylaw.ps1');
        assert.strictEqual(placed.file, '/p/a.bylaw.ps1');
    });

    it('underlines one character when the line can\'t be read', () => {
        const placed = placeDiagnostic(diagnostic({ file: '/p/gone.bylaw.ps1', line: 3, column: 0 }), readLine, '/p/a.bylaw.ps1');
        assert.deepStrictEqual([placed.startLine, placed.startCharacter, placed.endCharacter], [2, 0, 1]);
    });

    it('keeps the severity, code and link', () => {
        const placed = placeDiagnostic(diagnostic({ severity: 'Warning', code: 'BYL3029' }), readLine, '/p/a.bylaw.ps1');
        assert.strictEqual(placed.severity, 'Warning');
        assert.strictEqual(placed.code, 'BYL3029');
        assert.ok(placed.helpUri.endsWith('#byl2001'));
    });
});

describe('wordEnd', () => {
    it('ends a word at the first character that isn\'t part of a name or path', () => {
        assert.strictEqual(wordEnd('Field networkAcls.ipRules[*] | Must', 6), 28);
    });

    it('takes one character where there is no word', () => {
        assert.strictEqual(wordEnd("Must -Be 'Disabled", 9), 10);
    });
});

describe('cleanMessage', () => {
    it('uses LF line endings, without trailing space', () => {
        assert.strictEqual(cleanMessage('The file failed: At a:4 char:50\r\n+ x\r\n\r\n'), 'The file failed: At a:4 char:50\n+ x');
    });
});

describe('groupByFile', () => {
    it('groups diagnostics by their file, in order', () => {
        const a = placeDiagnostic(diagnostic({}), readLine, '/p/a.bylaw.ps1');
        const b = placeDiagnostic(diagnostic({ file: '/p/bylaw.json', line: 1, column: 0 }), readLine, '/p/a.bylaw.ps1');
        const grouped = groupByFile([a, b, a]);
        assert.deepStrictEqual([...grouped.keys()], ['/p/a.bylaw.ps1', '/p/bylaw.json']);
        assert.strictEqual(grouped.get('/p/a.bylaw.ps1')?.length, 2);
    });
});
