// Bylaw: Convert to Bylaw's check of a JSON file, and how a selection's results are summed up.
// Nothing here depends on VS Code, so it can be tested in Node.

/** The files Bylaw: Convert to Bylaw takes: JSON, as ConvertTo-Bylaw reads it, with or without comments. */
export const convertibleFile = /\.jsonc?$/i;

/**
 * Why a JSON file has nothing to convert, or undefined when it may have: a policy or initiative
 * definition, with or without its properties object, or a policy rule on its own. It answers without
 * PowerShell, which can take a while to start. Text Node can't parse, such as JSON with comments,
 * and a list, are left to ConvertTo-Bylaw.
 */
export function jsonWithoutDefinition(name: string, text: string): string | undefined {
    let definition: unknown;
    try {
        definition = JSON.parse(text.replace(/^\uFEFF/, ''));
    } catch {
        return undefined;
    }
    if (Array.isArray(definition)) {
        return undefined;
    }
    if (typeof definition !== 'object' || definition === null) {
        return `${name} isn't a policy or initiative definition: it holds no JSON object.`;
    }
    const outer = definition as Record<string, unknown>;
    const inner = typeof outer.properties === 'object' && outer.properties !== null ? (outer.properties as Record<string, unknown>) : outer;
    const known = ['policyRule', 'policyDefinitions'].some((key) => key in inner || key in outer) || ('if' in outer && 'then' in outer);
    return known ? undefined : `${name} isn't a policy or initiative definition: it has no policyRule or policyDefinitions.`;
}

/** What a command did with one file of a selection. */
export interface Outcome {
    /** written: a new file; exists: one that was there, left as it is; shown: a rule on its own, opened unsaved; failed. */
    kind: 'written' | 'exists' | 'shown' | 'failed';
    /** The file written, or the one that exists. */
    file?: string;
    /** Why it failed, or a note on what was written, such as Condition blocks. */
    message?: string;
    /** For shown: the Bylaw to open. */
    script?: string;
}

/**
 * The message after a command ran on several files: what it wrote, what it left, and what failed,
 * such as "Wrote 3 behaviour test files, left 1 that exists, and 2 failed: the Bylaw output says why."
 */
export function summarise(outcomes: Outcome[], noun: { one: string; many: string }, skipped: number): string {
    const count = (kind: Outcome['kind']): number => outcomes.filter((outcome) => outcome.kind === kind).length;
    const plural = (n: number, one: string, many: string): string => `${n} ${n === 1 ? one : many}`;
    const parts = [`Wrote ${plural(count('written'), noun.one, noun.many)}`];
    const noted = outcomes.filter((outcome) => outcome.kind === 'written' && outcome.message).length;
    if (noted) {
        parts[0] += ` (${noted} with a note in the Bylaw output)`;
    }
    if (count('exists')) {
        parts.push(`left ${plural(count('exists'), 'that exists', 'that exist')}`);
    }
    if (count('shown')) {
        parts.push(`skipped ${plural(count('shown'), 'policy rule on its own', 'policy rules on their own')}`);
    }
    if (skipped) {
        parts.push(`skipped ${plural(skipped, 'other file', 'other files')}`);
    }
    if (count('failed')) {
        parts.push(`${count('failed')} failed: the Bylaw output says why`);
    }
    const last = parts.length > 1 ? `, and ${parts.pop()}` : '';
    return `${parts.join(', ')}${last}.`;
}
