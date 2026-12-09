// Bylaw: Create Behaviour Test's file name. Nothing here depends on VS Code, so it can be tested in
// Node.

/** The files Bylaw: Create Behaviour Test takes: a .bylaw.ps1 file, or a policy definition's JSON file. */
export const testableFile = /\.(bylaw\.ps1|json)$/i;

/** The behaviour test file for a .bylaw.ps1 or JSON file: beside it, named as it is with .Tests.ps1, as Pester finds it. */
export function testFileFor(file: string): string {
    return file.replace(testableFile, '.Tests.ps1');
}
