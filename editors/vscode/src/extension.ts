// The Bylaw extension (ADR-0060): BYL diagnostics in the Problems panel, from Test-Bylaw
// (ADR-0061), for .bylaw.ps1 files and policy definitions' JSON files (ADR-0067), a preview of a file's compiled JSON or Bicep, and a file of behaviour tests for a file's
// policies. Snippets and keyword highlighting are contributed in package.json.

import * as fs from 'fs';
import * as path from 'path';
import * as vscode from 'vscode';
import { jsonWithoutPolicy, testableFile, testFileFor } from './behaviourTest';
import { convertibleFile, jsonWithoutDefinition, Outcome, summarise } from './conversion';
import { BylawDiagnostic, groupByFile, PlacedDiagnostic, placeDiagnostic } from './diagnostics';
import { checkableJson, checksJson, jsonCheckVersion, jsonFile } from './jsonCheck';
import { PreviewFormat, previewFormat, PreviewState, previewText, projectFolder, projectFormat } from './preview';
import { BylawSession } from './session';

const bylawFile = /\.bylaw\.ps1$/i;
const previewScheme = 'bylaw-preview';

let session: BylawSession | undefined;
let output: vscode.OutputChannel;
let collection: vscode.DiagnosticCollection;

export function activate(context: vscode.ExtensionContext): void {
    output = vscode.window.createOutputChannel('Bylaw');
    collection = vscode.languages.createDiagnosticCollection('bylaw');
    context.subscriptions.push(output, collection, { dispose: () => session?.dispose() });

    context.subscriptions.push(
        vscode.workspace.onDidSaveTextDocument((document) => {
            if (setting<boolean>('checkOnSave') && isCheckable(document)) {
                void checkFile(context, document);
            }
            // Saving a file, or bylaw.json, can change any file's JSON, such as an initiative's
            // member's parameters, so every open preview compiles again.
            if (isBylawFile(document) || path.basename(document.fileName).toLowerCase() === 'bylaw.json') {
                refreshPreviews();
            }
        }),
        vscode.workspace.onDidOpenTextDocument((document) => {
            if (setting<boolean>('checkOnOpen') && isCheckable(document)) {
                void checkFile(context, document);
            }
        }),
        vscode.workspace.onDidCloseTextDocument((document) => {
            // A file's problems from checking it alone go when it closes; Check Workspace's stay
            // until the next check.
            if ((isBylawFile(document) || isJsonFile(document)) && !checkedWorkspace) {
                collection.delete(document.uri);
            }
            if (document.uri.scheme === previewScheme) {
                previews.delete(document.uri.toString());
            }
        }),
        vscode.workspace.registerTextDocumentContentProvider(previewScheme, {
            onDidChange: previewChanged.event,
            provideTextDocumentContent: (uri) => compilePreview(context, uri),
        }),
        previewChanged,
        vscode.commands.registerCommand('bylaw.showOutput', (uri?: vscode.Uri) => showPreview(uri)),
        vscode.commands.registerCommand('bylaw.showPreview', (uri?: vscode.Uri) => showPreview(uri, 'JSON')),
        vscode.commands.registerCommand('bylaw.showBicepPreview', (uri?: vscode.Uri) => showPreview(uri, 'Bicep')),
        vscode.commands.registerCommand('bylaw.createTest', (uri?: vscode.Uri, uris?: vscode.Uri[]) => createTests(context, uri, uris)),
        vscode.commands.registerCommand('bylaw.convert', (uri?: vscode.Uri, uris?: vscode.Uri[]) => convertFiles(context, uri, uris)),
        vscode.workspace.onDidChangeConfiguration((event) => {
            if (event.affectsConfiguration('bylaw.powerShellPath') || event.affectsConfiguration('bylaw.modulePath')) {
                restartSession();
            }
        }),
        vscode.workspace.onDidGrantWorkspaceTrust(() => restartSession()),
        vscode.commands.registerCommand('bylaw.checkWorkspace', () => checkWorkspace(context)),
        vscode.commands.registerCommand('bylaw.restartSession', () => restartSession()),
    );

    if (setting<boolean>('checkOnOpen')) {
        for (const document of vscode.workspace.textDocuments) {
            if (isCheckable(document)) {
                void checkFile(context, document);
            }
        }
    }
}

export function deactivate(): void {
    session?.dispose();
    session = undefined;
}

let checkedWorkspace = false;

function isBylawFile(document: vscode.TextDocument): boolean {
    return document.uri.scheme === 'file' && bylawFile.test(document.fileName);
}

function isJsonFile(document: vscode.TextDocument): boolean {
    return document.uri.scheme === 'file' && jsonFile.test(document.fileName);
}

/**
 * Whether opening or saving the document checks it: a .bylaw.ps1 file, or, with bylaw.checkJson, a
 * policy or initiative definition's JSON file. Other JSON, such as package.json, is never checked.
 */
function isCheckable(document: vscode.TextDocument): boolean {
    if (isBylawFile(document)) {
        return true;
    }
    return setting<boolean>('checkJson') !== false && isJsonFile(document) && checkableJson(path.basename(document.fileName), document.getText());
}

function setting<T>(name: string): T | undefined {
    return vscode.workspace.getConfiguration('bylaw').get<T>(name);
}

function restartSession(): void {
    session?.dispose();
    session = undefined;
    toldJsonVersion = false;
    refreshPreviews();
}

// The previews open, by their URI, each with the text it last compiled to.
const previews = new Map<string, PreviewState>();
const previewChanged = new vscode.EventEmitter<vscode.Uri>();

/**
 * A preview's URI: the source's path with .json, or .bicep, for .bylaw.ps1, so its tab is named for
 * the output and its format is known from its name, and the source in the query.
 */
function previewUri(source: vscode.Uri, format: PreviewFormat): vscode.Uri {
    const extension = format === 'Bicep' ? '.bicep' : '.json';
    return vscode.Uri.from({ scheme: previewScheme, path: source.path.replace(bylawFile, extension), query: source.toString() });
}

/**
 * Opens the compiled JSON, or Bicep, of a .bylaw.ps1 file beside it: the one given, or the active
 * editor's. Without a format, the one its bylaw.json sets, as Build-Bylaw would write it.
 */
async function showPreview(uri: vscode.Uri | undefined, chosen?: PreviewFormat): Promise<void> {
    const source = uri ?? vscode.window.activeTextEditor?.document.uri;
    if (!source || source.scheme !== 'file' || !bylawFile.test(source.fsPath)) {
        void vscode.window.showInformationMessage(`Open a .bylaw.ps1 file to see what it compiles to.`);
        return;
    }
    const format = chosen ?? projectFormat(source.fsPath, (file) => fs.existsSync(file), (file) => fs.readFileSync(file, 'utf8'));
    const document = await vscode.workspace.openTextDocument(previewUri(source, format));
    // JSON with comments, for the comments the preview adds while a file has errors. Bicep is
    // coloured by the Bicep extension, when it's installed, and is plain text without it.
    const language = format === 'JSON' ? 'jsonc' : (await vscode.languages.getLanguages()).includes('bicep') ? 'bicep' : 'plaintext';
    await vscode.languages.setTextDocumentLanguage(document, language);
    await vscode.window.showTextDocument(document, { viewColumn: vscode.ViewColumn.Beside, preserveFocus: true, preview: true });
}

function refreshPreviews(): void {
    for (const document of vscode.workspace.textDocuments) {
        if (document.uri.scheme === previewScheme) {
            previewChanged.fire(document.uri);
        }
    }
}

/** A preview's text: its source compiled in memory, as saved, with Build-Bylaw -PassThru, and -Format Bicep for a Bicep preview. */
async function compilePreview(context: vscode.ExtensionContext, uri: vscode.Uri): Promise<string> {
    const key = uri.toString();
    const state = previews.get(key) ?? {};
    previews.set(key, state);
    const file = vscode.Uri.parse(uri.query).fsPath;
    const format = previewFormat(uri.path);
    const folders = (vscode.workspace.workspaceFolders ?? []).filter((folder) => folder.uri.scheme === 'file').map((folder) => folder.uri.fsPath);
    try {
        await getSession(context).start();
    } catch (error) {
        return `// Bylaw can't compile files: ${(error as Error).message}\n// The Bylaw output channel says more. Bylaw: Restart Session tries again.\n`;
    }
    try {
        const results = await getSession(context).compile({
            path: file,
            project: projectFolder(file, folders, (candidate) => fs.existsSync(candidate)),
            restricted: !vscode.workspace.isTrusted,
            ...(format === 'Bicep' ? { format: 'Bicep' as const } : {}),
        });
        return previewText(file, state, results, undefined, format);
    } catch (error) {
        return previewText(file, state, undefined, (error as Error).message, format);
    }
}

/** A file command: its title in messages, and what it does with one file of a selection. */
interface FileCommand {
    /** Such as "create behaviour tests for", for "Bylaw can't create behaviour tests for a.json". */
    action: string;
    /** Such as "writing behaviour tests", for the progress notification. */
    progress: string;
    /** The files it takes, and how to say so. */
    takes: RegExp;
    prompt: string;
    /** What a summary counts. */
    noun: { one: string; many: string };
    run: (file: string) => Promise<Outcome>;
}

/**
 * Runs a file command on the files selected in the explorer, the one right-clicked, or the active
 * editor's, each as saved. One file opens what it made, or says why it couldn't; several run in turn,
 * behind a progress notification that can be cancelled, and end with a summary, with each failure in
 * the Bylaw output.
 */
async function runOnFiles(command: FileCommand, uri?: vscode.Uri, uris?: vscode.Uri[]): Promise<void> {
    const chosen = uris && uris.length > 0 ? uris : uri ? [uri] : vscode.window.activeTextEditor ? [vscode.window.activeTextEditor.document.uri] : [];
    const files = chosen.filter((item) => item.scheme === 'file' && command.takes.test(item.fsPath)).map((item) => item.fsPath);
    if (files.length === 0) {
        void vscode.window.showInformationMessage(command.prompt);
        return;
    }
    for (const document of vscode.workspace.textDocuments) {
        if (document.isDirty && files.some((file) => fileKey(file) === fileKey(document.fileName))) {
            await document.save();
        }
    }
    if (files.length === 1) {
        const file = files[0];
        const outcome = await vscode.window.withProgress(
            { location: vscode.ProgressLocation.Notification, title: `Bylaw: ${command.progress} for ${path.basename(file)}` },
            () => command.run(file),
        );
        await showOutcome(command, file, outcome);
        return;
    }
    const outcomes: Outcome[] = [];
    await vscode.window.withProgress(
        { location: vscode.ProgressLocation.Notification, title: `Bylaw: ${command.progress}`, cancellable: true },
        async (progress, token) => {
            for (const [index, file] of files.entries()) {
                if (token.isCancellationRequested) {
                    break;
                }
                progress.report({ message: `${index + 1} of ${files.length}: ${path.basename(file)}`, increment: 100 / files.length });
                const outcome = await command.run(file);
                outcomes.push(outcome);
                if (outcome.kind === 'failed') {
                    output.appendLine(`Bylaw can't ${command.action} ${file}: ${outcome.message}`);
                } else if (outcome.message) {
                    output.appendLine(`${outcome.file ?? file}: ${outcome.message}`);
                }
            }
        },
    );
    const summary = summarise(outcomes, command.noun, chosen.length - files.length);
    if (outcomes.some((outcome) => outcome.kind === 'failed')) {
        void vscode.window.showWarningMessage(summary, 'Show Output').then((choice) => {
            if (choice) {
                output.show();
            }
        });
    } else {
        void vscode.window.showInformationMessage(summary);
    }
}

/** What one file's command made, opened: the file written or found, or a rule's Bylaw, unsaved. */
async function showOutcome(command: FileCommand, file: string, outcome: Outcome): Promise<void> {
    switch (outcome.kind) {
        case 'failed':
            void vscode.window.showErrorMessage(`Bylaw can't ${command.action} ${path.basename(file)}: ${outcome.message}`);
            return;
        case 'shown': {
            const document = await vscode.workspace.openTextDocument({ language: 'powershell', content: outcome.script ?? '' });
            await vscode.window.showTextDocument(document);
            void vscode.window.showInformationMessage(`${path.basename(file)} is a policy rule on its own, so its Bylaw is shown, not saved: it needs a Policy block around it to build.`);
            return;
        }
        case 'exists':
            await vscode.window.showTextDocument(vscode.Uri.file(outcome.file ?? file));
            void vscode.window.showInformationMessage(`${path.basename(outcome.file ?? file)} already exists, so it's opened as it is.`);
            return;
        default:
            await vscode.window.showTextDocument(vscode.Uri.file(outcome.file ?? file));
            if (outcome.message) {
                void vscode.window.showInformationMessage(outcome.message);
            }
    }
}

/**
 * Writes behaviour tests for .bylaw.ps1 files' policies, or policy definitions' JSON files, beside
 * each, as <name>.Tests.ps1, with New-BylawTest. A test file that exists is left as it is.
 */
function createTests(context: vscode.ExtensionContext, uri?: vscode.Uri, uris?: vscode.Uri[]): Promise<void> {
    return runOnFiles(
        {
            action: 'create behaviour tests for',
            progress: 'writing behaviour tests',
            takes: testableFile,
            prompt: 'Open a .bylaw.ps1 file, or a policy definition\'s JSON file, to create behaviour tests for its policies.',
            noun: { one: 'behaviour test file', many: 'behaviour test files' },
            run: (file) => createTest(context, file),
        },
        uri,
        uris,
    );
}

async function createTest(context: vscode.ExtensionContext, file: string): Promise<Outcome> {
    const testFile = testFileFor(file);
    if (fs.existsSync(testFile)) {
        return { kind: 'exists', file: testFile };
    }
    // A JSON file that isn't a policy definition is refused before PowerShell starts.
    if (/\.json$/i.test(file)) {
        const refused = jsonWithoutPolicy(path.basename(file), fs.readFileSync(file, 'utf8'));
        if (refused) {
            return { kind: 'failed', message: refused };
        }
    }
    let text: string;
    try {
        text = await getSession(context).scaffoldTest({ path: file, restricted: !vscode.workspace.isTrusted });
    } catch (error) {
        return { kind: 'failed', message: (error as Error).message };
    }
    // Not over a file made while the tests were being worked out.
    if (fs.existsSync(testFile)) {
        return { kind: 'exists', file: testFile };
    }
    fs.writeFileSync(testFile, text, { encoding: 'utf8' });
    return { kind: 'written', file: testFile };
}

/**
 * Converts policy and initiative definitions' JSON files to .bylaw.ps1 files beside each, named for
 * the definition, with ConvertTo-Bylaw, which proves each compiles back to the same definition
 * before writing it. A file that exists is left as it is.
 */
function convertFiles(context: vscode.ExtensionContext, uri?: vscode.Uri, uris?: vscode.Uri[]): Promise<void> {
    return runOnFiles(
        {
            action: 'convert',
            progress: 'converting to Bylaw',
            takes: convertibleFile,
            prompt: 'Open a policy or initiative definition\'s JSON file to convert it to Bylaw.',
            noun: { one: 'Bylaw file', many: 'Bylaw files' },
            run: (file) => convertFile(context, file),
        },
        uri,
        uris,
    );
}

async function convertFile(context: vscode.ExtensionContext, file: string): Promise<Outcome> {
    // A JSON file that isn't a definition is refused before PowerShell starts.
    const refused = jsonWithoutDefinition(path.basename(file), fs.readFileSync(file, 'utf8'));
    if (refused) {
        return { kind: 'failed', message: refused };
    }
    let results;
    try {
        results = await getSession(context).convert({ path: file });
    } catch (error) {
        return { kind: 'failed', message: (error as Error).message };
    }
    const errors = (result: (typeof results)[number]): string =>
        result.diagnostics.filter((diagnostic) => diagnostic.severity === 'Error').map((diagnostic) => `${diagnostic.code}: ${diagnostic.message}`).join(' ') || 'it couldn\'t be converted.';
    const done = results.filter((result) => result.status !== 'Failed');
    const failed = results.filter((result) => result.status === 'Failed');
    if (done.length === 0) {
        return { kind: 'failed', message: failed.length ? failed.map(errors).join(' ') : 'it has no definitions to convert.' };
    }
    const first = done[0];
    if (first.partial) {
        return { kind: 'shown', script: first.script ?? '' };
    }
    const notes: string[] = [];
    if (done.some((result) => result.status === 'EscapeHatch')) {
        notes.push('Some conditions are kept as JSON, in Condition blocks, as Bylaw has no keyword for them.');
    }
    if (failed.length) {
        notes.push(`${failed.map((result) => result.name).join(', ')} couldn't be converted: ${failed.map(errors).join(' ')}`);
    }
    const message = notes.length ? notes.join(' ') : undefined;
    return first.outputFile ? { kind: 'written', file: first.outputFile, message } : { kind: 'exists', file: first.target, message };
}

function getSession(context: vscode.ExtensionContext): BylawSession {
    if (!session) {
        // In a workspace VS Code doesn't trust, the paths come only from user settings
        // (restrictedConfigurations in package.json), and files run in restricted mode.
        const modulePath = setting<string>('modulePath') || undefined;
        session = new BylawSession({
            powerShellPath: setting<string>('powerShellPath') || 'pwsh',
            serverScript: context.asAbsolutePath(path.join('powershell', 'server.ps1')),
            modulePath,
            log: (line) => output.appendLine(line),
        });
        session.start().then(
            (version) => output.appendLine(`Bylaw ${version}, in ${setting<string>('powerShellPath') || 'pwsh'}${modulePath ? ` from ${modulePath}` : ''}.`),
            (error: Error) => reportSessionError(error),
        );
    }
    return session;
}

let reported = false;

function reportSessionError(error: Error): void {
    output.appendLine(error.message);
    if (reported) {
        return;
    }
    reported = true;
    void vscode.window.showWarningMessage(`Bylaw can't check files: ${error.message}`, 'Show Output').then((choice) => {
        if (choice) {
            output.show();
        }
    });
}

let toldJsonVersion = false;

/**
 * Checks one file, as part of its project (Test-Bylaw -Partial), and shows its problems. A JSON file
 * needs a Bylaw that checks JSON; with an older one, the output says so once, and it isn't checked.
 */
async function checkFile(context: vscode.ExtensionContext, document: vscode.TextDocument): Promise<void> {
    checkedWorkspace = false;
    const file = document.fileName;
    let found: BylawDiagnostic[];
    try {
        if (isJsonFile(document)) {
            const version = await getSession(context).start();
            if (!checksJson(version)) {
                if (!toldJsonVersion) {
                    toldJsonVersion = true;
                    output.appendLine(`Bylaw ${version} doesn't check policy JSON files, so ${path.basename(file)} isn't checked. Update it to ${jsonCheckVersion} or later with Update-PSResource Bylaw.`);
                }
                return;
            }
        }
        found = await getSession(context).check({ paths: [file], partial: true, restricted: !vscode.workspace.isTrusted });
    } catch (error) {
        reportSessionError(error as Error);
        return;
    }
    const placed = found.map((diagnostic) => placeDiagnostic(diagnostic, readLine, file));
    const mine = placed.filter((diagnostic) => fileKey(diagnostic.file) === fileKey(file));
    collection.set(document.uri, toVsCode(mine));
    // A problem in another file, such as bylaw.json, is shown there too.
    for (const [other, list] of groupByFile(placed.filter((diagnostic) => !mine.includes(diagnostic)))) {
        collection.set(vscode.Uri.file(other), toVsCode(list));
    }
}

/** A path to compare by: PowerShell and VS Code can spell the same Windows path differently. */
function fileKey(file: string): string {
    const resolved = path.resolve(file);
    return process.platform === 'win32' ? resolved.toLowerCase() : resolved;
}

/** Checks every Bylaw file in the workspace, as a build does, with every check. */
async function checkWorkspace(context: vscode.ExtensionContext): Promise<void> {
    const folders = (vscode.workspace.workspaceFolders ?? []).filter((folder) => folder.uri.scheme === 'file');
    if (folders.length === 0) {
        void vscode.window.showInformationMessage('Open a folder to check its Bylaw files.');
        return;
    }
    await vscode.window.withProgress({ location: vscode.ProgressLocation.Window, title: 'Bylaw: checking the workspace' }, async () => {
        const placed: PlacedDiagnostic[] = [];
        for (const folder of folders) {
            try {
                const found = await getSession(context).check({ paths: [folder.uri.fsPath], partial: false, restricted: !vscode.workspace.isTrusted });
                placed.push(...found.map((diagnostic) => placeDiagnostic(diagnostic, readLine, folder.uri.fsPath)));
            } catch (error) {
                reportSessionError(error as Error);
                return;
            }
        }
        collection.clear();
        for (const [file, list] of groupByFile(placed)) {
            collection.set(vscode.Uri.file(file), toVsCode(list));
        }
        checkedWorkspace = true;
        const count = placed.length;
        vscode.window.setStatusBarMessage(`Bylaw: ${count === 0 ? 'no problems' : count === 1 ? '1 problem' : `${count} problems`} in the workspace`, 5000);
    });
}

/** A line of a file, from its open editor if it has one, so positions match what's shown. */
function readLine(file: string, line: number): string | undefined {
    const open = vscode.workspace.textDocuments.find((document) => fileKey(document.fileName) === fileKey(file));
    if (open) {
        return line < open.lineCount ? open.lineAt(line).text : undefined;
    }
    try {
        return fs.readFileSync(file, 'utf8').split(/\r?\n/)[line];
    } catch {
        return undefined;
    }
}

function toVsCode(list: PlacedDiagnostic[]): vscode.Diagnostic[] {
    return list.map((placed) => {
        const range = new vscode.Range(placed.startLine, placed.startCharacter, placed.endLine, placed.endCharacter);
        const severity = placed.severity === 'Error' ? vscode.DiagnosticSeverity.Error
            : placed.severity === 'Warning' ? vscode.DiagnosticSeverity.Warning
                : vscode.DiagnosticSeverity.Information;
        const diagnostic = new vscode.Diagnostic(range, placed.message, severity);
        diagnostic.source = 'Bylaw';
        diagnostic.code = placed.helpUri ? { value: placed.code, target: vscode.Uri.parse(placed.helpUri) } : placed.code;
        return diagnostic;
    });
}
