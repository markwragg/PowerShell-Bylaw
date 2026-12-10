import * as assert from 'assert';
import { jsonWithoutDefinition, Outcome, summarise } from '../src/conversion';

describe('jsonWithoutDefinition', () => {
    const rule = { if: { field: 'type', equals: 'x' }, then: { effect: 'deny' } };

    it('passes a policy, an initiative, and a policy rule on its own', () => {
        assert.strictEqual(jsonWithoutDefinition('p.json', JSON.stringify({ name: 'p', properties: { policyRule: rule } })), undefined);
        assert.strictEqual(jsonWithoutDefinition('p.json', JSON.stringify({ policyRule: rule })), undefined);
        assert.strictEqual(jsonWithoutDefinition('s.json', JSON.stringify({ properties: { policyDefinitions: [] } })), undefined);
        assert.strictEqual(jsonWithoutDefinition('r.json', JSON.stringify(rule)), undefined);
        assert.strictEqual(jsonWithoutDefinition('p.json', String.fromCharCode(0xfeff) + JSON.stringify({ properties: { policyRule: rule } })), undefined);
    });

    it('refuses JSON that has none', () => {
        assert.strictEqual(jsonWithoutDefinition('package.json', '{ "name": "x" }'), "package.json isn't a policy or initiative definition: it has no policyRule or policyDefinitions.");
        assert.match(jsonWithoutDefinition('n.json', '42') ?? '', /holds no JSON object/);
    });

    it('leaves a list, and text it can\'t parse, to ConvertTo-Bylaw', () => {
        assert.strictEqual(jsonWithoutDefinition('l.json', '[]'), undefined);
        assert.strictEqual(jsonWithoutDefinition('c.jsonc', '{ // a comment\n "properties": {} }'), undefined);
    });
});

describe('summarise', () => {
    const noun = { one: 'Bylaw file', many: 'Bylaw files' };

    it('counts what was written, left and failed', () => {
        const outcomes: Outcome[] = [
            { kind: 'written', file: 'a' },
            { kind: 'written', file: 'b', message: 'Condition blocks' },
            { kind: 'exists', file: 'c' },
            { kind: 'shown', script: 'Resource' },
            { kind: 'failed', message: 'no' },
            { kind: 'failed', message: 'no' },
        ];
        assert.strictEqual(
            summarise(outcomes, noun, 1),
            'Wrote 2 Bylaw files (1 with a note in the Bylaw output), left 1 that exists, skipped 1 policy rule on its own, skipped 1 other file, and 2 failed: the Bylaw output says why.',
        );
    });

    it('says only what happened', () => {
        assert.strictEqual(summarise([{ kind: 'written' }], noun, 0), 'Wrote 1 Bylaw file.');
        assert.strictEqual(summarise([{ kind: 'exists' }, { kind: 'exists' }], noun, 0), 'Wrote 0 Bylaw files, and left 2 that exist.');
    });
});
