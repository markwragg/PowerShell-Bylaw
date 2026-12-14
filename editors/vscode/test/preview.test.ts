import * as assert from 'assert';
import * as path from 'path';
import { previewFormat, PreviewState, previewText, projectFolder, projectFormat, settingsFile } from '../src/preview';
import { CompiledResult } from '../src/session';

const policy: CompiledResult = { kind: 'Policy', name: 'a', line: 1, json: '{\n  "name": "a"\n}' };
const file = path.join(path.sep, 'p', 'a.bylaw.ps1');

describe('previewText', () => {
    it('shows one policy as its JSON, with nothing added', () => {
        assert.strictEqual(previewText(file, {}, [policy]), '{\n  "name": "a"\n}\n');
    });

    it('names each policy and initiative when a file has several', () => {
        const text = previewText(file, {}, [policy, { kind: 'Initiative', name: 'set', line: 9, json: '{}\n' }]);
        assert.strictEqual(text, '// Policy a, from line 1\n{\n  "name": "a"\n}\n\n// Initiative set, from line 9\n{}\n');
    });

    it('says when a file defines nothing', () => {
        assert.match(previewText(file, {}, []), /^\/\/ a\.bylaw\.ps1 doesn't define a policy or an initiative/);
    });

    it('shows the errors, and no JSON, when a file has never compiled', () => {
        const text = previewText(file, {}, undefined, 'a.bylaw.ps1:4 [Field] BYL2001: Unknown alias.\n');
        assert.strictEqual(text, "// a.bylaw.ps1 doesn't compile, so there is no JSON to show yet. Its errors, also in the Problems panel:\n//   a.bylaw.ps1:4 [Field] BYL2001: Unknown alias.\n");
    });

    it('keeps the last JSON below the errors while a file doesn\'t compile, and drops the errors once it does', () => {
        const state: PreviewState = {};
        previewText(file, state, [policy]);
        const failing = previewText(file, state, undefined, 'one\ntwo');
        assert.match(failing, /^\/\/ a\.bylaw\.ps1 doesn't compile now, so this is the JSON it last compiled to/);
        assert.ok(failing.endsWith('//   one\n//   two\n\n{\n  "name": "a"\n}\n'), failing);
        assert.strictEqual(previewText(file, state, [policy]), '{\n  "name": "a"\n}\n');
    });
});

describe('previewText, for Bicep', () => {
    const bicep: CompiledResult = { ...policy, text: "targetScope = 'managementGroup'\n" };

    it('shows the Bicep, not the JSON', () => {
        assert.strictEqual(previewText(file, {}, [bicep], undefined, 'Bicep'), "targetScope = 'managementGroup'\n");
        assert.strictEqual(previewText(file, {}, [bicep]), '{\n  "name": "a"\n}\n', 'the JSON preview shows the JSON');
    });

    it('names each policy and initiative when a file has several, with Bicep comments', () => {
        const text = previewText(file, {}, [bicep, { kind: 'Initiative', name: 'set', line: 9, json: '{}', text: "module def_a 'a.bicep' = {}" }], undefined, 'Bicep');
        assert.strictEqual(text, "// Policy a, from line 1\ntargetScope = 'managementGroup'\n\n// Initiative set, from line 9\nmodule def_a 'a.bicep' = {}\n");
    });

    it('says there is no Bicep yet, or keeps the last Bicep, while a file doesn\'t compile', () => {
        const state: PreviewState = {};
        assert.match(previewText(file, state, undefined, 'BYL2001', 'Bicep'), /^\/\/ a\.bylaw\.ps1 doesn't compile, so there is no Bicep to show yet\./);
        previewText(file, state, [bicep], undefined, 'Bicep');
        const failing = previewText(file, state, undefined, 'BYL2001', 'Bicep');
        assert.match(failing, /^\/\/ a\.bylaw\.ps1 doesn't compile now, so this is the Bicep it last compiled to\./);
        assert.ok(failing.endsWith("targetScope = 'managementGroup'\n"), failing);
    });
});

describe('previewFormat', () => {
    it('is Bicep for a .bicep preview, and JSON otherwise', () => {
        assert.strictEqual(previewFormat('/p/a.bicep'), 'Bicep');
        assert.strictEqual(previewFormat('/p/a.BICEP'), 'Bicep');
        assert.strictEqual(previewFormat('/p/a.json'), 'JSON');
    });
});

describe('projectFolder', () => {
    const root = path.join(path.sep, 'repo');
    const nested = path.join(root, 'policies', 'storage', 'a.bylaw.ps1');

    it('is the nearest folder with bylaw.json', () => {
        const settings = path.join(root, 'policies', 'bylaw.json');
        assert.strictEqual(projectFolder(nested, [root], (candidate) => candidate === settings), path.join(root, 'policies'));
    });

    it('is the workspace folder when no bylaw.json is found', () => {
        assert.strictEqual(projectFolder(nested, [root], () => false), root);
    });

    it('doesn\'t look above the workspace folder', () => {
        const above = path.join(path.sep, 'bylaw.json');
        assert.strictEqual(projectFolder(nested, [root], (candidate) => candidate === above), root);
    });

    it('uses the innermost workspace folder holding the file', () => {
        const inner = path.join(root, 'policies');
        assert.strictEqual(projectFolder(nested, [root, inner], () => false), inner);
    });

    it('is undefined for a file outside every workspace folder', () => {
        assert.strictEqual(projectFolder(path.join(path.sep, 'elsewhere', 'a.bylaw.ps1'), [root], () => false), undefined);
    });
});

describe('settingsFile and projectFormat', () => {
    const root = path.join(path.sep, 'repo');
    const nested = path.join(root, 'policies', 'storage', 'a.bylaw.ps1');
    const files = (contents: Record<string, string>) => ({
        exists: (file: string) => file in contents,
        read: (file: string) => contents[file],
    });

    it('finds the nearest bylaw.json at or above the file, as Bylaw does', () => {
        const { exists } = files({ [path.join(root, 'bylaw.json')]: '{}', [path.join(root, 'policies', 'bylaw.json')]: '{}' });
        assert.strictEqual(settingsFile(nested, exists), path.join(root, 'policies', 'bylaw.json'));
    });

    it('looks no higher than a folder with .git in it', () => {
        const { exists } = files({ [path.join(root, 'policies', '.git')]: '', [path.join(root, 'bylaw.json')]: '{}' });
        assert.strictEqual(settingsFile(nested, exists), undefined);
    });

    it('is Bicep when bylaw.json sets it, in any case', () => {
        const { exists, read } = files({ [path.join(root, 'bylaw.json')]: '{ "languageVersion": "1.0", "format": "bicep" }' });
        assert.strictEqual(projectFormat(nested, exists, read), 'Bicep');
    });

    it('is JSON for another format, no bylaw.json, or one that doesn\'t parse', () => {
        const epac = files({ [path.join(root, 'bylaw.json')]: '{ "format": "Epac" }' });
        assert.strictEqual(projectFormat(nested, epac.exists, epac.read), 'JSON');
        assert.strictEqual(projectFormat(nested, () => false, () => ''), 'JSON');
        const broken = files({ [path.join(root, 'bylaw.json')]: '{ "format": ' });
        assert.strictEqual(projectFormat(nested, broken.exists, broken.read), 'JSON');
    });
});
