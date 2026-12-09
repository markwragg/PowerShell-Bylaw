import * as assert from 'assert';
import * as path from 'path';
import { testFileFor } from '../src/behaviourTest';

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
