// The Bylaw extension (ADR-0060): BYL diagnostics in the Problems panel, from Test-Bylaw
// (ADR-0061). Snippets and keyword highlighting are contributed in package.json.

import * as fs from 'fs';
import * as path from 'path';
import * as vscode from 'vscode';
import { BylawDiagnostic, groupByFile, PlacedDiagnostic, placeDiagnostic } from './diagnostics';
import { BylawSession } from './session';

const bylawFile = /\.bylaw\.ps1$/i;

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
        }),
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
