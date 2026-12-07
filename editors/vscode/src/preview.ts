// The compiled JSON preview's text, and the project a file is built with when it can't be built
// alone. Nothing here depends on VS Code, so it can be tested in Node.

import * as path from 'path';
import { CompiledResult } from './session';

/** The last JSON a file compiled to, kept to show while it has errors. */
export interface PreviewState {
    text?: string;
}

/**
 * The preview's text: the file's JSON as Build-Bylaw writes it, a comment naming each policy and
 * initiative when it has more than one, and, while the file doesn't compile, its errors above the
 * JSON it last compiled to. The preview is JSON with comments, so the comments don't show as errors.
 */
export function previewText(file: string, state: PreviewState, results?: CompiledResult[], error?: string): string {
    const name = path.basename(file);
    if (results) {
        state.text = compiledText(name, results);
        return state.text;
    }
    const errors = (error ?? '').split(/\r?\n/).filter((line) => line.trim()).map((line) => `//   ${line}`);
    if (state.text === undefined) {
        return [`// ${name} doesn't compile, so there is no JSON to show yet. Its errors, also in the Problems panel:`, ...errors, ''].join('\n');
    }
    return [`// ${name} doesn't compile now, so this is the JSON it last compiled to. Its errors, also in the Problems panel:`, ...errors, '', state.text].join('\n');
}

function compiledText(name: string, results: CompiledResult[]): string {
    if (results.length === 0) {
        return `// ${name} doesn't define a policy or an initiative.\n`;
    }
    if (results.length === 1) {
        return withNewline(results[0].json);
    }
    return results.map((result) => `// ${result.kind} ${result.name}, from line ${result.line}\n${withNewline(result.json)}`).join('\n');
}

function withNewline(text: string): string {
    return text.endsWith('\n') ? text : text + '\n';
}

/**
 * The folder to build when a file can't be built alone: the nearest folder holding bylaw.json, from
 * the file's folder up to its workspace folder, or the workspace folder. Undefined for a file outside
 * every workspace folder, which is only ever built alone.
 */
export function projectFolder(file: string, workspaceFolders: string[], exists: (file: string) => boolean): string | undefined {
    const within = workspaceFolders
        .filter((folder) => isWithin(file, folder))
        .sort((a, b) => b.length - a.length)[0];
    if (!within) {
        return undefined;
    }
    for (let folder = path.dirname(file); isWithin(folder, within); folder = path.dirname(folder)) {
        if (exists(path.join(folder, 'bylaw.json'))) {
            return folder;
        }
        if (path.dirname(folder) === folder) {
            break;
        }
    }
    return within;
}

function isWithin(file: string, folder: string): boolean {
    const relative = path.relative(folder, file);
    return relative === '' || (!relative.startsWith('..') && !path.isAbsolute(relative));
}
