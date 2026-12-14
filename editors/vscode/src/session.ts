// The extension's PowerShell session: powershell/server.ps1, started once, which imports Bylaw and
// answers each check with Test-Bylaw's diagnostics (ADR-0061), each compile with Build-Bylaw's
// JSON for the preview, and each request for behaviour tests with a Pester file. Nothing here
// depends on VS Code, so it can be tested in Node against the module in the same commit.

import { ChildProcessWithoutNullStreams, spawn } from 'child_process';
import * as readline from 'readline';
import { BylawDiagnostic } from './diagnostics';

export interface SessionOptions {
    /** pwsh, or a path to it. */
    powerShellPath: string;
    /** powershell/server.ps1. */
    serverScript: string;
    /** A module to import instead of the installed Bylaw, such as a repository's src/Bylaw.psd1. */
    modulePath?: string;
    /** Called with each line the session writes that isn't an answer, for the output channel. */
    log?: (line: string) => void;
}

export interface CheckRequest {
    paths: string[];
    /** Leave out the checks that need the rest of the project (Test-Bylaw -Partial). */
    partial: boolean;
    /** Run only Bylaw's keywords (Test-Bylaw -Restricted), for files VS Code doesn't trust. */
    restricted: boolean;
}

export interface CompileRequest {
    /** The .bylaw.ps1 file to compile. */
    path: string;
    /** Built in its place when the file alone fails only for an initiative member defined elsewhere (BYL3120). */
    project?: string;
    /** Run only Bylaw's keywords (Build-Bylaw -Restricted), for files VS Code doesn't trust. */
    restricted: boolean;
    /** Build Bicep, whatever bylaw.json says (Build-Bylaw -Format Bicep). Needs Bylaw 1.2.0 or later. */
    format?: 'Bicep';
}

export interface TestRequest {
    /** The .bylaw.ps1 file to write behaviour tests for. */
    path: string;
    /** Build it in restricted mode (New-BylawTest -Restricted), for files VS Code doesn't trust. */
    restricted: boolean;
}

export interface ConvertRequest {
    /** The JSON file to convert, beside which each definition is written as <name>.bylaw.ps1. */
    path: string;
}

/** A definition ConvertTo-Bylaw converted, or tried to. */
export interface ConversionResult {
    name: string;
    /** Converted; EscapeHatch, with some conditions as JSON in Condition blocks; or Failed. */
    status: 'Converted' | 'EscapeHatch' | 'Failed';
    /** A policy rule on its own, which isn't written: script is its Bylaw. */
    partial: boolean;
    script?: string | null;
    /** The file written, or empty when target existed and was left as it is. */
    outputFile?: string | null;
    target: string;
    diagnostics: { severity: string; code: string; message: string }[];
}

/** A policy or initiative the file compiles to, as Build-Bylaw writes it. */
export interface CompiledResult {
    kind: 'Policy' | 'Initiative';
    name: string;
    line: number;
    /** The definition as JSON, in every format. */
    json: string;
    /** What the file holds: Bicep for a Bicep build, or the JSON. Missing from a server before this one. */
    text?: string;
}

interface Answer {
    ready?: boolean;
    version?: string;
    error?: string;
    id?: number;
    diagnostics?: BylawDiagnostic[];
    results?: CompiledResult[];
    text?: string;
    conversions?: ConversionResult[];
}

interface Pending {
    resolve: (answer: Answer) => void;
    reject: (error: Error) => void;
}

const marker = 'BYLAW:';

export class BylawSession {
    private process: ChildProcessWithoutNullStreams | undefined;
    private ready: Promise<string> | undefined;
    private nextId = 1;
    private readonly pending = new Map<number, Pending>();

    constructor(private readonly options: SessionOptions) {}

    /** Starts the session, if it isn't running, and resolves with Bylaw's version once it's ready. */
    start(): Promise<string> {
        if (this.ready) {
            return this.ready;
        }
        const args = ['-NoLogo', '-NoProfile', '-NonInteractive', '-File', this.options.serverScript];
        if (this.options.modulePath) {
            args.push('-ModulePath', this.options.modulePath);
        }
        this.ready = new Promise<string>((resolve, reject) => {
            let child: ChildProcessWithoutNullStreams;
            try {
                child = spawn(this.options.powerShellPath, args, { stdio: 'pipe', windowsHide: true });
            } catch (error) {
                this.ready = undefined;
                reject(error as Error);
                return;
            }
            this.process = child;
            let started = false;
            // A process's events count only while it is the session's: once dispose() has replaced
            // it, its exit mustn't stop the new one.
            const current = () => this.process === child;
            child.on('error', (error) => {
                if (current()) {
                    this.stopped(new Error(`Couldn't start PowerShell (${this.options.powerShellPath}): ${error.message}`));
                }
                if (!started) {
                    reject(error);
                }
            });
            child.on('exit', (code) => {
                const error = new Error(`The Bylaw PowerShell session ended (exit code ${code}).`);
                if (current()) {
                    this.stopped(error);
                }
                if (!started) {
                    reject(error);
                }
            });
            readline.createInterface({ input: child.stderr }).on('line', (line) => this.options.log?.(line));
            readline.createInterface({ input: child.stdout }).on('line', (line) => {
                if (!current()) {
                    return;
                }
                if (!line.startsWith(marker)) {
                    this.options.log?.(line);
                    return;
                }
                let answer: Answer;
                try {
                    answer = JSON.parse(line.substring(marker.length));
                } catch {
                    this.options.log?.(line);
                    return;
                }
                if (answer.ready !== undefined) {
                    started = true;
                    if (answer.ready) {
                        resolve(answer.version ?? '');
                    } else {
                        reject(new Error(answer.error ?? 'Bylaw could not be imported.'));
                    }
                    return;
                }
                const pending = answer.id === undefined ? undefined : this.pending.get(answer.id);
                if (!pending || answer.id === undefined) {
                    return;
                }
                this.pending.delete(answer.id);
                if (answer.error !== undefined) {
                    pending.reject(new Error(answer.error));
                } else {
                    pending.resolve(answer);
                }
            });
        });
        return this.ready;
    }

    /** Checks the paths with Test-Bylaw, starting the session first if it isn't running. */
    async check(request: CheckRequest): Promise<BylawDiagnostic[]> {
        return (await this.send({ ...request })).diagnostics ?? [];
    }

    /** Compiles a file in memory with Build-Bylaw -PassThru. Rejects with the build's errors, one a line. */
    async compile(request: CompileRequest): Promise<CompiledResult[]> {
        return (await this.send({ command: 'compile', ...request })).results ?? [];
    }

    /** A Pester file of behaviour tests for a .bylaw.ps1 file's policies, from New-BylawTest -PassThru, for Bylaw: Create Behaviour Test. Needs Bylaw 1.1.0 or later. */
    async scaffoldTest(request: TestRequest): Promise<string> {
        return (await this.send({ command: 'scaffoldTest', ...request })).text ?? '';
    }

    /** Converts a JSON file's definitions to .bylaw.ps1 files beside it, with ConvertTo-Bylaw. */
    async convert(request: ConvertRequest): Promise<ConversionResult[]> {
        return (await this.send({ command: 'convert', ...request })).conversions ?? [];
    }

    private async send(request: object): Promise<Answer> {
        await this.start();
        const child = this.process;
        if (!child) {
            throw new Error('The Bylaw PowerShell session isn\'t running.');
        }
        const id = this.nextId++;
        return new Promise<Answer>((resolve, reject) => {
            this.pending.set(id, { resolve, reject });
            child.stdin.write(JSON.stringify({ id, ...request }) + '\n');
        });
    }

    /** Ends the session. The next check starts a new one. */
    dispose(): void {
        const child = this.process;
        this.stopped(new Error('The Bylaw PowerShell session was stopped.'));
        if (child && child.exitCode === null) {
            child.stdin.end();
            child.kill();
        }
    }

    private stopped(error: Error): void {
        this.process = undefined;
        this.ready = undefined;
        for (const pending of this.pending.values()) {
            pending.reject(error);
        }
        this.pending.clear();
    }
}
