// The Bylaw extension (ADR-0060): BYL diagnostics in the Problems panel, from Test-Bylaw
// (ADR-0061), a preview of a file's compiled JSON, and a file of behaviour tests for a file's
// policies. Snippets and keyword highlighting are contributed in package.json.

import * as fs from 'fs';
import * as path from 'path';
import * as vscode from 'vscode';
import { jsonWithoutPolicy, testableFile, testFileFor } from './behaviourTest';
import { BylawDiagnostic, groupByFile, PlacedDiagnostic, placeDiagnostic } from './diagnostics';
import { PreviewState, previewText, projectFolder } from './preview';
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
            if (setting<boolean>('checkOnSave') && isBylawFile(document)) {
                void checkFile(context, document);
            }
            // Saving a file, or bylaw.json, can change any file's JSON, such as an initiative's
            // member's parameters, so every open preview compiles again.
            if (isBylawFile(document) || path.basename(document.fileName).toLowerCase() === 'bylaw.json') {
                refreshPreviews();
            }
        }),
        vscode.workspace.onDidOpenTextDocument((document) => {
            if (setting<boolean>('checkOnOpen') && isBylawFile(document)) {
                void checkFile(context, document);
            }
        }),
        vscode.workspace.onDidCloseTextDocument((document) => {
            // A file's problems from checking it alone go when it closes; Check Workspace's stay
            // until the next check.
            if (isBylawFile(document) && !checkedWorkspace) {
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
        vscode.commands.registerCommand('bylaw.showPreview', (uri?: vscode.Uri) => showPreview(uri)),
        vscode.commands.registerCommand('bylaw.createTest', (uri?: vscode.Uri) => createTest(context, uri)),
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
            if (isBylawFile(document)) {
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

function setting<T>(name: string): T | undefined {
    return vscode.workspace.getConfiguration('bylaw').get<T>(name);
}

function restartSession(): void {
    session?.dispose();
    session = undefined;
    refreshPreviews();
}

// The previews open, by their URI, each with the JSON it last compiled to.
const previews = new Map<string, PreviewState>();
const previewChanged = new vscode.EventEmitter<vscode.Uri>();

/** A preview's URI: the source's path with .json for .bylaw.ps1, so its tab is named for the output, and the source in the query. */
function previewUri(source: vscode.Uri): vscode.Uri {
    return vscode.Uri.from({ scheme: previewScheme, path: source.path.replace(bylawFile, '.json'), query: source.toString() });
}

/** Opens the compiled JSON of a .bylaw.ps1 file beside it: the one given, or the active editor's. */
async function showPreview(uri?: vscode.Uri): Promise<void> {
    const source = uri ?? vscode.window.activeTextEditor?.document.uri;
    if (!source || source.scheme !== 'file' || !bylawFile.test(source.fsPath)) {
        void vscode.window.showInformationMessage('Open a .bylaw.ps1 file to see its compiled JSON.');
        return;
    }
    const document = await vscode.workspace.openTextDocument(previewUri(source));
    // JSON with comments, for the comments the preview adds while a file has errors.
    await vscode.languages.setTextDocumentLanguage(document, 'jsonc');
    await vscode.window.showTextDocument(document, { viewColumn: vscode.ViewColumn.Beside, preserveFocus: true, preview: true });
}

function refreshPreviews(): void {
    for (const document of vscode.workspace.textDocuments) {
        if (document.uri.scheme === previewScheme) {
            previewChanged.fire(document.uri);
        }
    }
}

/** A preview's text: its source compiled in memory, as saved, with Build-Bylaw -PassThru. */
async function compilePreview(context: vscode.ExtensionContext, uri: vscode.Uri): Promise<string> {
    const key = uri.toString();
    const state = previews.get(key) ?? {};
    previews.set(key, state);
    const file = vscode.Uri.parse(uri.query).fsPath;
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
        });
        return previewText(file, state, results);
    } catch (error) {
        return previewText(file, state, undefined, (error as Error).message);
    }
}

/**
 * Writes behaviour tests for a .bylaw.ps1 file's policies, or a policy definition's JSON file, beside
 * it, as <name>.Tests.ps1, and opens them: the file given, or the active editor's, as saved. Opens the
 * test file instead if it exists.
 */
async function createTest(context: vscode.ExtensionContext, uri?: vscode.Uri): Promise<void> {
    const source = uri ?? vscode.window.activeTextEditor?.document.uri;
    if (!source || source.scheme !== 'file' || !testableFile.test(source.fsPath)) {
        void vscode.window.showInformationMessage('Open a .bylaw.ps1 file, or a policy definition\'s JSON file, to create behaviour tests for its policies.');
        return;
    }
    const file = source.fsPath;
    const testFile = testFileFor(file);
    if (fs.existsSync(testFile)) {
        await vscode.window.showTextDocument(vscode.Uri.file(testFile));
        void vscode.window.showInformationMessage(`${path.basename(testFile)} already exists, so it's opened as it is.`);
        return;
    }
    // The tests are made from the file as saved.
    const open = vscode.workspace.textDocuments.find((document) => fileKey(document.fileName) === fileKey(file));
    if (open?.isDirty) {
        await open.save();
    }
    // A JSON file that isn't a policy definition is refused before PowerShell starts.
    if (/\.json$/i.test(file)) {
        const refused = jsonWithoutPolicy(path.basename(file), fs.readFileSync(file, 'utf8'));
        if (refused) {
            void vscode.window.showErrorMessage(`Bylaw can't create behaviour tests for ${path.basename(file)}: ${refused}`);
            return;
        }
    }
    let text: string;
    try {
        text = await vscode.window.withProgress(
            { location: vscode.ProgressLocation.Notification, title: `Bylaw: writing behaviour tests for ${path.basename(file)}` },
            () => getSession(context).scaffoldTest({ path: file, restricted: !vscode.workspace.isTrusted }),
        );
    } catch (error) {
        void vscode.window.showErrorMessage(`Bylaw can't create behaviour tests for ${path.basename(file)}: ${(error as Error).message}`);
        return;
    }
    // Not over a file made while the tests were being worked out.
    if (fs.existsSync(testFile)) {
        void vscode.window.showWarningMessage(`${path.basename(testFile)} was created meanwhile, so it's left as it is.`);
        return;
    }
    fs.writeFileSync(testFile, text, { encoding: 'utf8' });
    await vscode.window.showTextDocument(vscode.Uri.file(testFile));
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

/** Checks one file, as part of its project (Test-Bylaw -Partial), and shows its problems. */
async function checkFile(context: vscode.ExtensionContext, document: vscode.TextDocument): Promise<void> {
    checkedWorkspace = false;
    const file = document.fileName;
    let found: BylawDiagnostic[];
    try {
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
