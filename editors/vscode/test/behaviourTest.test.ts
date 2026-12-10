import * as assert from 'assert';
import * as path from 'path';
import { jsonWithoutPolicy, testFileFor } from '../src/behaviourTest';

describe('testFileFor', () => {
    it('names the test file beside the policy, with .Tests.ps1', () => {
        assert.strictEqual(testFileFor(path.join('p', 'storage-tls.bylaw.ps1')), path.join('p', 'storage-tls.Tests.ps1'));
    });

    it('matches .bylaw.ps1 in any case', () => {
        assert.strictEqual(testFileFor('Storage.Bylaw.PS1'), 'Storage.Tests.ps1');
    });

    it('names the test file for a policy definition\'s JSON file', () => {
        assert.strictEqual(testFileFor(path.join('p', 'deny-public-ip.json')), path.join('p', 'deny-public-ip.Tests.ps1'));
        assert.strictEqual(testFileFor('Policy.JSON'), 'Policy.Tests.ps1');
    });
});

describe('jsonWithoutPolicy', () => {
    const rule = { if: { field: 'type', equals: 'x' }, then: { effect: 'deny' } };

    it('passes a policy definition, with or without its properties object', () => {
        assert.strictEqual(jsonWithoutPolicy('p.json', JSON.stringify({ name: 'p', properties: { policyRule: rule } })), undefined);
        assert.strictEqual(jsonWithoutPolicy('p.json', JSON.stringify({ mode: 'All', policyRule: rule })), undefined);
        assert.strictEqual(jsonWithoutPolicy('p.json', '\uFEFF' + JSON.stringify({ properties: { policyRule: rule } })), undefined);
    });

    it("refuses JSON that isn't a policy definition, as New-BylawTest does", () => {
        assert.match(jsonWithoutPolicy('package.json', '{ "name": "x" }') ?? '', /^package\.json isn't a policy definition: it has no policyRule\.$/);
        assert.match(jsonWithoutPolicy('list.json', '[1, 2]') ?? '', /holds no JSON object/);
        assert.match(jsonWithoutPolicy('set.json', '{ "properties": { "policyDefinitions": [] } }') ?? '', /is an initiative \(a policy set definition\)/);
    });

    it("leaves text it can't parse to New-BylawTest", () => {
        assert.strictEqual(jsonWithoutPolicy('p.json', '{ // a comment\n "properties": {} }'), undefined);
    });

    it("answers quickly for a large file that isn't a policy", () => {
        const big = JSON.stringify({ types: Array.from({ length: 50000 }, (_, index) => ({ name: `type${index}`, aliases: ['a', 'b', 'c'] })) });
        const started = Date.now();
        assert.ok(jsonWithoutPolicy('aliases.json', big));
        assert.ok(Date.now() - started < 2000);
    });
});
