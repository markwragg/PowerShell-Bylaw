// Bylaw: Create Behaviour Test's file name. Nothing here depends on VS Code, so it can be tested in
// Node.

/** The behaviour test file for a .bylaw.ps1 file: beside it, named as it is with .Tests.ps1, as Pester finds it. */
export function testFileFor(file: string): string {
    return file.replace(/\.bylaw\.ps1$/i, '.Tests.ps1');
}
