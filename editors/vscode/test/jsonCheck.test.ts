import * as assert from 'assert';
import { checkableJson, checksJson, parseJsonc } from '../src/jsonCheck';

describe('checkableJson', () => {
    const rule = { if: { field: 'type', equals: 'x' }, then: { effect: 'deny' } };

    it('checks a policy definition, with or without its properties object', () => {
        assert.strictEqual(checkableJson('p.json', JSON.stringify({ name: 'p', properties: { policyRule: rule } })), true);
        assert.strictEqual(checkableJson('p.json', JSON.stringify({ mode: 'All', policyRule: rule })), true);
        assert.strictEqual(checkableJson('p.json', '﻿' + JSON.stringify({ properties: { policyRule: rule } })), true);
    });

    it('checks an initiative definition', () => {
        assert.strictEqual(checkableJson('set.json', JSON.stringify({ properties: { policyDefinitions: [] } })), true);
    });

    it('checks a definition with comments and trailing commas, as JSONC has them', () => {
        const text = '{\n  // the rule\n  "properties": { /* EPAC */ "policyRule": { "if": { "field": "type", "equals": "https://x//y" }, "then": { "effect": "deny" }, }, },\n}';
        assert.strictEqual(checkableJson('p.jsonc', text), true);
    });

    it("never checks JSON that isn't a definition", () => {
        assert.strictEqual(checkableJson('package.json', '{ "name": "x", "scripts": {} }'), false);
        assert.strictEqual(checkableJson('tsconfig.json', '{\n  // options\n  "compilerOptions": { "strict": true, },\n}'), false);
        assert.strictEqual(checkableJson('rule.json', JSON.stringify(rule)), false);
        assert.strictEqual(checkableJson('list.json', '[1, 2]'), false);
        assert.strictEqual(checkableJson('broken.json', '{ "properties": '), false);
        assert.strictEqual(checkableJson('odd.json', '{ "properties": { "policyRule": "text" } }'), false);
    });

    it('never checks bylaw.json, a project\'s settings', () => {
        assert.strictEqual(checkableJson('Bylaw.json', JSON.stringify({ policyRule: rule })), false);
    });
});

describe('parseJsonc', () => {
    it('keeps // inside a string', () => {
        assert.deepStrictEqual(parseJsonc('{ "a": "https://x" // note\n}'), { a: 'https://x' });
    });

    it('keeps an escaped quote inside a string', () => {
        assert.deepStrictEqual(parseJsonc('{ "a": "say \\"hi\\" // not a comment" /* c */ }'), { a: 'say "hi" // not a comment' });
    });
});

describe('checksJson', () => {
    it('is true from Bylaw 1.4.0', () => {
        assert.strictEqual(checksJson('1.4.0'), true);
        assert.strictEqual(checksJson('1.5.0-beta'), true);
        assert.strictEqual(checksJson('2.0.0'), true);
    });

    it('is false before it, and for a version it can\'t read', () => {
        assert.strictEqual(checksJson('1.3.2'), false);
        assert.strictEqual(checksJson('0.12.0-beta'), false);
        assert.strictEqual(checksJson(''), false);
    });
});
