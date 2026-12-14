// The compiled JSON and Bicep previews' text, and the project a file is built with when it can't be
// built alone. Nothing here depends on VS Code, so it can be tested in Node.

import * as path from 'path';
import { CompiledResult } from './session';

/** The last text a file compiled to, kept to show while it has errors. */
export interface PreviewState {
    text?: string;
}

/** What a preview shows: the JSON, or the Bicep Build-Bylaw -Format Bicep writes. Both take // comments. */
export type PreviewFormat = 'JSON' | 'Bicep';

/** A preview's format, from its file name: .bicep for Bicep, JSON otherwise. */
export function previewFormat(previewPath: string): PreviewFormat {
    return /\.bicep$/i.test(previewPath) ? 'Bicep' : 'JSON';
}

/**
 * The preview's text: the file's JSON, or Bicep, as Build-Bylaw writes it, a comment naming each
 * policy and initiative when it has more than one, and, while the file doesn't compile, its errors
 * above what it last compiled to. The JSON preview is JSON with comments, and Bicep has // comments,
 * so the comments don't show as errors.
 */
export function previewText(file: string, state: PreviewState, results?: CompiledResult[], error?: string, format: PreviewFormat = 'JSON'): string {
    const name = path.basename(file);
    if (results) {
        state.text = compiledText(name, results, format);
        return state.text;
    }
    const errors = (error ?? '').split(/\r?\n/).filter((line) => line.trim()).map((line) => `//   ${line}`);
    if (state.text === undefined) {
        return [`// ${name} doesn't compile, so there is no ${format} to show yet. Its errors, also in the Problems panel:`, ...errors, ''].join('\n');
    }
    return [`// ${name} doesn't compile now, so this is the ${format} it last compiled to. Its errors, also in the Problems panel:`, ...errors, '', state.text].join('\n');
}

function compiledText(name: string, results: CompiledResult[], format: PreviewFormat): string {
    if (results.length === 0) {
        return `// ${name} doesn't define a policy or an initiative.\n`;
    }
    const textOf = (result: CompiledResult) => withNewline(format === 'Bicep' ? (result.text ?? result.json) : result.json);
    if (results.length === 1) {
        return textOf(results[0]);
    }
    return results.map((result) => `// ${result.kind} ${result.name}, from line ${result.line}\n${textOf(result)}`).join('\n');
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

/**
 * The bylaw.json Build-Bylaw uses for a file: the nearest one at or above its folder, looking no
 * higher than a folder with .git in it, as Bylaw looks. Undefined when there is none.
 */
export function settingsFile(file: string, exists: (file: string) => boolean): string | undefined {
    for (let folder = path.dirname(file); ; folder = path.dirname(folder)) {
        const candidate = path.join(folder, 'bylaw.json');
        if (exists(candidate)) {
            return candidate;
        }
        if (exists(path.join(folder, '.git')) || path.dirname(folder) === folder) {
            return undefined;
        }
    }
}

/**
 * The format a file's preview button shows: Bicep when its bylaw.json sets "format": "Bicep", as
 * Build-Bylaw would write it, and JSON otherwise, including for a bylaw.json that doesn't parse,
 * whose errors the preview shows.
 */
export function projectFormat(file: string, exists: (file: string) => boolean, read: (file: string) => string): PreviewFormat {
    const settings = settingsFile(file, exists);
    if (!settings) {
        return 'JSON';
    }
    try {
        const format = (JSON.parse(read(settings)) as { format?: unknown }).format;
        return typeof format === 'string' && format.toLowerCase() === 'bicep' ? 'Bicep' : 'JSON';
    } catch {
        return 'JSON';
    }
}

function isWithin(file: string, folder: string): boolean {
    const relative = path.relative(folder, file);
    return relative === '' || (!relative.startsWith('..') && !path.isAbsolute(relative));
}
