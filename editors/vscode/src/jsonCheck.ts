// Which JSON files the extension checks as policy definitions, with Test-Bylaw (ADR-0067), and which
// Bylaw can check them. Nothing here depends on VS Code, so it can be tested in Node.

/** The JSON files the extension may check: .json and .jsonc, as Test-Bylaw reads them. */
export const jsonFile = /\.jsonc?$/i;

/** The first Bylaw that checks policy JSON with Test-Bylaw. */
export const jsonCheckVersion = '1.4.0';

/**
 * Whether a JSON file is a policy or initiative definition to check: an object with a policyRule or
 * policyDefinitions, in its properties object or without one, as the portal, EPAC and Azure's own
 * definitions have them. Anything else, such as package.json, tsconfig.json with its comments, a
 * policy rule on its own or a list, isn't checked, so the extension never reports a problem in a
 * file that isn't Bylaw's. bylaw.json is a project's settings, not a definition.
 */
export function checkableJson(name: string, text: string): boolean {
    if (name.toLowerCase() === 'bylaw.json') {
        return false;
    }
    const parsed = parseJsonc(text);
    if (!isObject(parsed)) {
        return false;
    }
    const inner = isObject(parsed.properties) ? parsed.properties : parsed;
    return isObject(inner.policyRule) || Array.isArray(inner.policyDefinitions);
}

/** Whether a Bylaw version, such as 1.4.0 or 1.5.0-beta, checks policy JSON. */
export function checksJson(version: string): boolean {
    const [major, minor] = version.split(/[.-]/).map((part) => Number.parseInt(part, 10));
    if (Number.isNaN(major) || Number.isNaN(minor)) {
        return false;
    }
    const [wantMajor, wantMinor] = jsonCheckVersion.split('.').map((part) => Number.parseInt(part, 10));
    return major > wantMajor || (major === wantMajor && minor >= wantMinor);
}

/**
 * JSON, with comments and trailing commas as JSONC allows, parsed; undefined for anything that still
 * isn't JSON.
 */
export function parseJsonc(text: string): unknown {
    const bare = text.replace(/^﻿/, '');
    try {
        return JSON.parse(bare);
    } catch {
        // Comments and trailing commas, then once more.
    }
    try {
        return JSON.parse(withoutComments(bare).replace(/,(\s*[}\]])/g, '$1'));
    } catch {
        return undefined;
    }
}

/** The text with its // and /* comments blanked, leaving strings, such as a URL's //, as they are. */
function withoutComments(text: string): string {
    let result = '';
    let index = 0;
    while (index < text.length) {
        const character = text[index];
        if (character === '"') {
            const start = index++;
            while (index < text.length && text[index] !== '"') {
                index += text[index] === '\\' ? 2 : 1;
            }
            result += text.slice(start, ++index);
        } else if (character === '/' && text[index + 1] === '/') {
            while (index < text.length && text[index] !== '\n') {
                index++;
            }
        } else if (character === '/' && text[index + 1] === '*') {
            const end = text.indexOf('*/', index + 2);
            index = end === -1 ? text.length : end + 2;
            result += ' ';
        } else {
            result += character;
            index++;
        }
    }
    return result;
}

function isObject(value: unknown): value is Record<string, unknown> {
    return typeof value === 'object' && value !== null && !Array.isArray(value);
}
