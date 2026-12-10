// Bylaw: Create Behaviour Test's file name, and its check of a JSON file. Nothing here depends on VS
// Code, so it can be tested in Node.

/** The files Bylaw: Create Behaviour Test takes: a .bylaw.ps1 file, or a policy definition's JSON file. */
export const testableFile = /\.(bylaw\.ps1|json)$/i;

/** The behaviour test file for a .bylaw.ps1 or JSON file: beside it, named as it is with .Tests.ps1, as Pester finds it. */
export function testFileFor(file: string): string {
    return file.replace(testableFile, '.Tests.ps1');
}

/**
 * Why a JSON file has no policy to test, as New-BylawTest would say, or undefined when it may have
 * one. It answers without PowerShell, which can take a while to start, so a file that isn't a policy
 * definition, such as package.json, is refused at once. Text Node can't parse, such as JSON with
 * comments, is left to New-BylawTest.
 */
export function jsonWithoutPolicy(name: string, text: string): string | undefined {
    let definition: unknown;
    try {
        definition = JSON.parse(text.replace(/^\uFEFF/, ''));
    } catch {
        return undefined;
    }
    if (!isObject(definition)) {
        return `${name} isn't a policy definition: it holds no JSON object.`;
    }
    const properties = isObject(definition.properties) ? definition.properties : definition;
    if ('policyDefinitions' in properties) {
        return `${name} is an initiative (a policy set definition), so it has no policies to test: an initiative's behaviour is its policies'.`;
    }
    if (!isObject(properties.policyRule)) {
        return `${name} isn't a policy definition: it has no policyRule.`;
    }
    return undefined;
}

function isObject(value: unknown): value is Record<string, unknown> {
    return typeof value === 'object' && value !== null && !Array.isArray(value);
}
