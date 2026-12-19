// The PowerShell session against the module in this commit, src/Bylaw.psd1, so the extension and
// Test-Bylaw can't drift apart. Needs PowerShell 7 as pwsh, or BYLAW_PWSH.

import * as assert from 'assert';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';
import { BylawSession } from '../src/session';

const extensionRoot = path.resolve(__dirname, '..', '..');
const modulePath = path.resolve(extensionRoot, '..', '..', 'src', 'Bylaw.psd1');
const powerShellPath = process.env.BYLAW_PWSH || 'pwsh';

function project(files: Record<string, string>): string {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'bylaw-session-'));
    // A repository root, so no bylaw.json above it is found.
    fs.mkdirSync(path.join(root, '.git'));
    for (const [name, text] of Object.entries(files)) {
        fs.writeFileSync(path.join(root, name), text);
    }
    return root;
}

const clean = [
    "Policy 'clean' {",
    "    Properties @{ DisplayName = 'Clean' }",
    "    Resource 'Microsoft.Storage/storageAccounts' {",
    "        Require 'r' { Field publicNetworkAccess | Must -Be 'Disabled' }",
    '    }',
    '    Effect Deny',
    '}',
    '',
].join('\n');

describe('BylawSession, with this commit\'s module', function () {
    // Importing the module takes a few seconds, and more on a CI runner.
    this.timeout(120000);
    let session: BylawSession;
    const logged: string[] = [];

    before(() => {
        session = new BylawSession({ powerShellPath, serverScript: path.join(extensionRoot, 'powershell', 'server.ps1'), modulePath, log: (line) => logged.push(line) });
    });

    after(() => session.dispose());

    it('starts, and says which Bylaw it imported', async () => {
        const version = await session.start();
        assert.match(version, /^\d+\.\d+\.\d+/);
    });

    it('returns nothing for a file with no problems', async () => {
        const root = project({ 'clean.bylaw.ps1': clean });
        const found = await session.check({ paths: [path.join(root, 'clean.bylaw.ps1')], partial: true, restricted: false });
        assert.deepStrictEqual(found, []);
    });

    it('returns each problem with its code, place and link', async () => {
        const root = project({ 'a.bylaw.ps1': clean.replace('publicNetworkAccess', 'publicNetworkAccez') });
        const file = path.join(root, 'a.bylaw.ps1');
        const found = await session.check({ paths: [file], partial: true, restricted: false });
        assert.strictEqual(found.length, 1);
        const [field] = found;
        assert.strictEqual(field.code, 'BYL2001');
        assert.strictEqual(field.severity, 'Error');
        assert.strictEqual(path.resolve(field.file).toLowerCase(), path.resolve(file).toLowerCase());
        assert.strictEqual(field.line, 4);
        assert.strictEqual(field.column, 23);
        assert.strictEqual(field.keyword, 'Field');
        assert.match(field.helpUri, /#byl2001$/);
    });

    it('reads and answers paths with characters outside ASCII', async () => {
        // On Windows PowerShell's console code page, such as 850, garbled the path, so the file
        // wasn't found.
        const parent = project({});
        const root = path.join(parent, 'José-✓');
        fs.mkdirSync(root);
        const file = path.join(root, 'a.bylaw.ps1');
        fs.writeFileSync(file, clean.replace('publicNetworkAccess', 'publicNetworkAccez'));
        const found = await session.check({ paths: [file], partial: true, restricted: false });
        assert.strictEqual(found.length, 1, JSON.stringify(found));
        assert.strictEqual(found[0].code, 'BYL2001');
        assert.strictEqual(path.resolve(found[0].file).toLowerCase(), path.resolve(file).toLowerCase());
    });

    it('gives a syntax error its line and column', async () => {
        const root = project({ 'b.bylaw.ps1': clean.replace("'Disabled' }", "'Disabled }") });
        const found = await session.check({ paths: [path.join(root, 'b.bylaw.ps1')], partial: true, restricted: false });
        const syntax = found.find((diagnostic) => diagnostic.code === 'BYL5010');
        assert.ok(syntax, JSON.stringify(found));
        assert.strictEqual(syntax.line, 4);
        assert.ok(syntax.column > 1);
    });

    it('leaves out a member defined in another file with partial, and reports it without', async () => {
        const initiative = "Initiative 'set' {\n    Properties @{ DisplayName = 'Set' }\n    PolicyDefinition 'defined-elsewhere'\n}\n";
        const root = project({ 'set.bylaw.ps1': initiative, 'bylaw.json': '{ "languageVersion": "1.0", "definitionScope": "/providers/Microsoft.Management/managementGroups/contoso" }' });
        const file = path.join(root, 'set.bylaw.ps1');
        assert.deepStrictEqual(await session.check({ paths: [file], partial: true, restricted: false }), []);
        const full = await session.check({ paths: [file], partial: false, restricted: false });
        assert.deepStrictEqual(full.map((diagnostic) => diagnostic.code), ['BYL3120']);
    });

    it('checks a policy definition\'s JSON file, by the same checks', async () => {
        const definition = JSON.stringify({
            name: 'deny-storage',
            properties: {
                displayName: 'No public storage',
                mode: 'All',
                policyRule: {
                    if: { allOf: [{ field: 'type', equals: 'Microsoft.Storage/storageAccounts' }, { field: 'Microsoft.Storage/storageAccounts/publicNetworkAccez', equals: 'Enabled' }] },
                    then: { effect: 'deny' },
                },
            },
        }, null, 2);
        const root = project({ 'deny-storage.json': definition });
        const file = path.join(root, 'deny-storage.json');
        const found = await session.check({ paths: [file], partial: true, restricted: false });
        assert.deepStrictEqual(found.map((diagnostic) => diagnostic.code), ['BYL2001'], JSON.stringify(found));
        assert.strictEqual(path.resolve(found[0].file).toLowerCase(), path.resolve(file).toLowerCase());
        assert.match(found[0].message, /'Microsoft\.Storage\/storageAccounts\/publicNetworkAccez'/);
        fs.writeFileSync(file, definition.replace('publicNetworkAccez', 'publicNetworkAccess'));
        assert.deepStrictEqual(await session.check({ paths: [file], partial: true, restricted: true }), []);
    });

    it('checks in restricted mode when asked, running only Bylaw\'s keywords', async () => {
        const root = project({ 'c.bylaw.ps1': '$names = Get-ChildItem\n' + clean });
        const found = await session.check({ paths: [path.join(root, 'c.bylaw.ps1')], partial: true, restricted: true });
        assert.ok(found.some((diagnostic) => diagnostic.code === 'BYL1068'), JSON.stringify(found));
    });

    it('answers several checks at once, each with its own', async () => {
        const root = project({ 'clean.bylaw.ps1': clean, 'a.bylaw.ps1': clean.replace("'clean'", "'a'").replace('publicNetworkAccess', 'publicNetworkAccez') });
        const [first, second] = await Promise.all([
            session.check({ paths: [path.join(root, 'clean.bylaw.ps1')], partial: true, restricted: false }),
            session.check({ paths: [path.join(root, 'a.bylaw.ps1')], partial: true, restricted: false }),
        ]);
        assert.deepStrictEqual(first, []);
        assert.deepStrictEqual(second.map((diagnostic) => diagnostic.code), ['BYL2001']);
    });

    it('compiles a file to the JSON Build-Bylaw writes', async () => {
        const root = project({ 'clean.bylaw.ps1': clean });
        const results = await session.compile({ path: path.join(root, 'clean.bylaw.ps1'), restricted: false });
        assert.strictEqual(results.length, 1);
        assert.strictEqual(results[0].kind, 'Policy');
        assert.strictEqual(results[0].name, 'clean');
        assert.strictEqual(results[0].line, 1);
        const json = JSON.parse(results[0].json);
        assert.strictEqual(json.name, 'clean');
        assert.strictEqual(json.properties.policyRule.then.effect, 'Deny');
    });

    it('compiles with the format in bylaw.json', async () => {
        const epac = clean.replace("DisplayName = 'Clean'", "DisplayName = 'Clean'; Category = 'Storage'; Version = '1.0.0'");
        const root = project({ 'clean.bylaw.ps1': epac, 'bylaw.json': '{ "languageVersion": "1.0", "format": "Epac" }' });
        const [result] = await session.compile({ path: path.join(root, 'clean.bylaw.ps1'), restricted: false });
        assert.match(JSON.parse(result.json).$schema, /enterprise-azure-policy-as-code/);
    });

    it('gives the JSON as the text without a format', async () => {
        const root = project({ 'clean.bylaw.ps1': clean });
        const [result] = await session.compile({ path: path.join(root, 'clean.bylaw.ps1'), restricted: false });
        assert.strictEqual(result.text, result.json);
    });

    it('compiles a file to the Bicep Build-Bylaw writes with format Bicep, and still gives its JSON', async () => {
        const root = project({ 'clean.bylaw.ps1': clean });
        const [result] = await session.compile({ path: path.join(root, 'clean.bylaw.ps1'), restricted: false, format: 'Bicep' });
        assert.match(result.text ?? '', /^\/\/ Generated by Bylaw from clean\.bylaw\.ps1\./);
        assert.match(result.text ?? '', /^resource policy 'Microsoft\.Authorization\/policyDefinitions@[\d-]+' = \{$/m);
        assert.strictEqual(JSON.parse(result.json).name, 'clean');
    });

    it('compiles to Bicep with format Bicep, whatever bylaw.json says', async () => {
        const root = project({ 'clean.bylaw.ps1': clean, 'bylaw.json': '{ "languageVersion": "1.0", "format": "PlainJson" }' });
        const [result] = await session.compile({ path: path.join(root, 'clean.bylaw.ps1'), restricted: false, format: 'Bicep' });
        assert.match(result.text ?? '', /^targetScope = 'managementGroup'$/m);
    });

    it('deploys an initiative\'s members from its project as modules in Bicep', async () => {
        const initiative = "Initiative 'set' {\n    Properties @{ DisplayName = 'Set' }\n    PolicyDefinition 'clean'\n}\n";
        const root = project({ 'set.bylaw.ps1': initiative, 'clean.bylaw.ps1': clean, 'bylaw.json': '{ "languageVersion": "1.0" }' });
        const results = await session.compile({ path: path.join(root, 'set.bylaw.ps1'), project: root, restricted: false, format: 'Bicep' });
        assert.deepStrictEqual(results.map((result) => result.name), ['set']);
        assert.match(results[0].text ?? '', /^module def_clean 'clean\.bicep' = \{\}$/m);
    });

    it('rejects a file that doesn\'t compile with its errors', async () => {
        const root = project({ 'a.bylaw.ps1': clean.replace('publicNetworkAccess', 'publicNetworkAccez') });
        await assert.rejects(session.compile({ path: path.join(root, 'a.bylaw.ps1'), restricted: false }), /BYL2001/);
    });

    it('builds the project for an initiative whose member is in another file, and returns only the initiative', async () => {
        const initiative = "Initiative 'set' {\n    Properties @{ DisplayName = 'Set' }\n    PolicyDefinition 'clean'\n}\n";
        const root = project({ 'set.bylaw.ps1': initiative, 'clean.bylaw.ps1': clean, 'bylaw.json': '{ "languageVersion": "1.0", "definitionScope": "/providers/Microsoft.Management/managementGroups/contoso" }' });
        const file = path.join(root, 'set.bylaw.ps1');
        await assert.rejects(session.compile({ path: file, restricted: false }), /BYL3120/);
        const results = await session.compile({ path: file, project: root, restricted: false });
        assert.deepStrictEqual(results.map((result) => result.name), ['set']);
        assert.match(JSON.parse(results[0].json).properties.policyDefinitions[0].policyDefinitionId, /managementGroups\/contoso.*\/clean$/);
    });

    it('writes behaviour tests that import the module it was given, by its path from the test', async () => {
        const root = project({ 'clean.bylaw.ps1': clean });
        const text = await session.scaffoldTest({ path: path.join(root, 'clean.bylaw.ps1'), restricted: false });
        assert.match(text, /\$script:Policy = Build-Bylaw \(Join-Path \$PSScriptRoot 'clean\.bylaw\.ps1'\) -PassThru/);
        assert.match(text, /Describe 'Clean' \{/);
        assert.match(text, /publicNetworkAccess = 'Disabled'/);
        assert.match(text, /New-StorageAccount \| Should -BeCompliantWith \$Policy/);
        assert.match(text, /It 'is denied when publicNetworkAccess is Enabled'/);
        // A different drive or root is named in full.
        assert.match(text, /Import-Module (\(Join-Path \$PSScriptRoot '[^']*Bylaw\.psd1'\)|'[^']*Bylaw\.psd1') -Force/);
    });

    it('writes behaviour tests for a policy definition\'s JSON file, which read the file', async () => {
        const definition = JSON.stringify({
            name: 'deny-storage',
            properties: {
                displayName: 'No storage accounts',
                mode: 'All',
                policyRule: { if: { field: 'type', equals: 'Microsoft.Storage/storageAccounts' }, then: { effect: 'deny' } },
            },
        });
        const root = project({ 'deny-storage.json': definition });
        const text = await session.scaffoldTest({ path: path.join(root, 'deny-storage.json'), restricted: false });
        assert.match(text, /\$script:Policy = Join-Path \$PSScriptRoot 'deny-storage\.json'/);
        assert.match(text, /Describe 'No storage accounts' \{/);
    });

    it('refuses behaviour tests for JSON that isn\'t a policy definition', async () => {
        const root = project({ 'package.json': '{ "name": "x" }' });
        await assert.rejects(session.scaffoldTest({ path: path.join(root, 'package.json'), restricted: false }), /isn't a policy definition/);
    });

    it('converts a policy definition\'s JSON file to a .bylaw.ps1 file beside it, named for the policy, and leaves it once it exists', async () => {
        const definition = JSON.stringify({
            name: 'deny-storage',
            properties: {
                displayName: 'No storage accounts',
                mode: 'All',
                policyRule: { if: { field: 'type', equals: 'Microsoft.Storage/storageAccounts' }, then: { effect: 'deny' } },
            },
        });
        const root = project({ 'from-portal.json': definition });
        const [first] = await session.convert({ path: path.join(root, 'from-portal.json') });
        assert.strictEqual(first.status, 'Converted');
        assert.strictEqual(first.outputFile, path.join(root, 'deny-storage.bylaw.ps1'));
        assert.match(fs.readFileSync(path.join(root, 'deny-storage.bylaw.ps1'), 'utf8'), /^Policy 'deny-storage' \{/m);
        const [again] = await session.convert({ path: path.join(root, 'from-portal.json') });
        assert.ok(!again.outputFile);
        assert.strictEqual(again.target, path.join(root, 'deny-storage.bylaw.ps1'));
    });

    it('returns a policy rule on its own, without writing it, and a definition it can\'t convert as Failed', async () => {
        const root = project({
            'rule.json': JSON.stringify({ if: { field: 'type', equals: 'Microsoft.Storage/storageAccounts' }, then: { effect: 'deny' } }),
            'other.json': '{ "name": "x" }',
        });
        const [rule] = await session.convert({ path: path.join(root, 'rule.json') });
        assert.ok(rule.partial);
        assert.match(rule.script ?? '', /Resource 'Microsoft\.Storage\/storageAccounts'/);
        assert.ok(!fs.existsSync(path.join(root, 'rule.bylaw.ps1')));
        const [other] = await session.convert({ path: path.join(root, 'other.json') });
        assert.strictEqual(other.status, 'Failed');
        assert.ok(other.diagnostics.some((diagnostic) => diagnostic.severity === 'Error' && /^BYL6/.test(diagnostic.code)));
    });

    it('refuses behaviour tests for a file with only an initiative', async () => {
        const initiative = [
            "Initiative 'set' {",
            "    Properties @{ DisplayName = 'Set' }",
            "    PolicyDefinition -Id '/providers/Microsoft.Authorization/policyDefinitions/404c3081-a854-4457-ae30-26a93ef643f9' -ReferenceId 'secure-transfer'",
            '}',
            '',
        ].join('\n');
        const root = project({ 'set.bylaw.ps1': initiative });
        await assert.rejects(session.scaffoldTest({ path: path.join(root, 'set.bylaw.ps1'), restricted: false }), /has no policies to test/);
    });

    it('starts again after being stopped', async () => {
        session.dispose();
        const root = project({ 'clean.bylaw.ps1': clean });
        assert.deepStrictEqual(await session.check({ paths: [path.join(root, 'clean.bylaw.ps1')], partial: true, restricted: false }), []);
    });
});

describe('BylawSession, without a module it can use', function () {
    this.timeout(60000);

    it('says why it can\'t start', async () => {
        const session = new BylawSession({ powerShellPath, serverScript: path.join(extensionRoot, 'powershell', 'server.ps1'), modulePath: path.join(os.tmpdir(), 'no-such-module', 'Bylaw.psd1') });
        await assert.rejects(session.start(), /no-such-module|not loaded|was not/i);
        session.dispose();
    });

    it('says when PowerShell can\'t be found', async () => {
        const session = new BylawSession({ powerShellPath: path.join(os.tmpdir(), 'no-such-pwsh'), serverScript: path.join(extensionRoot, 'powershell', 'server.ps1') });
        await assert.rejects(session.start());
        session.dispose();
    });
});
