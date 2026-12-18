# Diagnostics catalogue (ADR-0037): BYL5xxx, reported by Build-Bylaw itself: settings, finding and
# running the files, and the build as a whole. Example is the corrected code.
@{
    Range       = 'BYL5xxx'
    Title       = 'Build and settings'
    Description = 'Reported by Build-Bylaw itself: reading bylaw.json and its parameters, finding and running the .bylaw.ps1 files, and checks across the whole build.'
    Diagnostics = @(
        @{
            Code        = 'BYL5001'
            Severity    = 'Error'
            Title       = 'bylaw.json isn''t valid'
            Explanation = 'The settings file isn''t valid JSON, or isn''t a JSON object.'
            Fix         = 'Correct the JSON. The file is an object of settings.'
            Example     = @'
{
  "languageVersion": "1.0",
  "definitionScope": "/providers/Microsoft.Management/managementGroups/contoso"
}
'@
        }
        @{
            Code        = 'BYL5002'
            Severity    = 'Error'
            Title       = 'Unknown setting'
            Explanation = 'bylaw.json has a key Bylaw doesn''t know, so a misspelled setting fails instead of being ignored. The message suggests the closest key.'
            Fix         = 'Use one of languageVersion, aliasCache, roleCache, initiativeOutputPath and definitionScope.'
        }
        @{
            Code        = 'BYL5003'
            Severity    = 'Error'
            Title       = 'Settings file not found'
            Explanation = 'The file given with -Settings doesn''t exist.'
            Fix         = 'Correct the path, or leave -Settings out to use the nearest bylaw.json at or above the -Path folder, if there is one.'
        }
        @{
            Code        = 'BYL5004'
            Severity    = 'Error'
            Title       = 'Unsupported languageVersion'
            Explanation = 'languageVersion pins the language''s behaviour, so upgrading Bylaw doesn''t change existing output. Only the versions this Bylaw knows are accepted, written as a string.'
            Fix         = 'Use a supported version, such as "1.0", in quotes.'
            Adr         = '0012'
        }
        @{
            Code        = 'BYL5005'
            Severity    = 'Error'
            Title       = 'Setting needs a path'
            Explanation = 'aliasCache, roleCache and initiativeOutputPath are paths, relative to bylaw.json, and must be non-empty strings.'
            Fix         = 'Give the setting a path, e.g. "aliasCache": "./aliases.json", or remove it.'
        }
        @{
            Code        = 'BYL5006'
            Severity    = 'Error'
            Title       = 'Invalid definition scope'
            Explanation = '-DefinitionScope and definitionScope are the management group or subscription the build''s policies are deployed at, as a resource ID, or a token your deployment replaces with one, written {name}.'
            Fix         = 'Use /providers/Microsoft.Management/managementGroups/<id> or /subscriptions/<id>, or a token such as {policyLocationResourceId}: a letter or underscore, then letters, digits and underscores, in braces.'
            Adr         = '0035'
        }
        @{
            Code        = 'BYL5007'
            Severity    = 'Error'
            Title       = 'Unknown output format'
            Explanation = 'format in bylaw.json isn''t one of the output formats. It sets the format for every build that uses the settings file, as -Format does for one build (ADR-0011).'
            Fix         = 'Set format to "PlainJson", the default, "Epac" or "Bicep", spelled as -Format spells it.'
            Example     = @'
{
  "format": "Epac"
}
'@
            Adr         = '0011'
        }
        @{
            Code        = 'BYL5008'
            Severity    = 'Error'
            Title       = 'Invalid suppress, warningsAsErrors, restricted, provenance or fileSuffix'
            Explanation = 'suppress in bylaw.json is an object of Bylaw diagnostic codes, each with the reason the project accepts it, and warningsAsErrors, restricted, provenance and fileSuffix are true or false (ADR-0054, ADR-0047, ADR-0019). A code that isn''t a Bylaw code, or one without a reason, is an error, so a suppression always says why.'
            Fix         = 'Give each code its reason, and warningsAsErrors, restricted, provenance and fileSuffix a boolean.'
            Example     = @'
{
  "suppress": {
    "BYL3029": "Parameters are kept for assignments that set them."
  },
  "warningsAsErrors": true
}
'@
            Adr         = '0054'
        }
        @{
            Code        = 'BYL5010'
            Severity    = 'Error'
            Title       = 'The file failed'
            Explanation = 'The .bylaw.ps1 file stopped with an error outside any Policy or Initiative block, for example in code at the top of the file. The message is PowerShell''s own.'
            Fix         = 'Fix the line the message points to, as in any script.'
        }
        @{
            Code        = 'BYL5011'
            Severity    = 'Error'
            Title       = 'The file wrote an error'
            Explanation = 'The .bylaw.ps1 file wrote an error outside any Policy or Initiative block without stopping, for example with Write-Error or a command that failed. The build treats it as an error, so problems aren''t lost.'
            Fix         = 'Fix the cause, or handle the error in the file.'
        }
        @{
            Code        = 'BYL5012'
            Severity    = 'Error'
            Title       = 'The file could not be compiled'
            Explanation = 'The file couldn''t be run at all, for example because it has a syntax error or couldn''t be read.'
            Fix         = 'Open the file in an editor with PowerShell support, which shows syntax errors, and fix them.'
        }
        @{
            Code        = 'BYL5013'
            Severity    = 'Error'
            Title       = 'Param( at the start of a block'
            Explanation = 'PowerShell reads Param( at the start of a scriptblock as a parameter declaration, not as the Param keyword, so the file can''t be parsed.'
            Fix         = 'Write Param Name without brackets, or put the call in parentheses: (Param Name).'
            Example     = @'
Effect (Param Effect)
'@
        }
        @{
            Code        = 'BYL5014'
            Severity    = 'Error'
            Title       = 'Arguments to a file run directly'
            Explanation = 'Running a .bylaw.ps1 file builds it and returns its JSON (ADR-0062). A build passes a file no arguments, and nothing in Build-Bylaw or bylaw.json can give it any, so JSON built from the arguments couldn''t be reproduced, and JSON built without them wouldn''t be what was asked for. This includes a value entered when PowerShell prompted for a mandatory parameter of the file''s param block.'
            Fix         = 'Run the file without arguments. For a value that changes per environment, declare a policy Parameter, which each assignment sets.'
            Example     = @'
Parameter AllowedLocations -Type Array -Default uksouth, ukwest
'@
            Adr         = '0062'
        }
        @{
            Code        = 'BYL5015'
            Severity    = 'Error'
            Title       = 'Unknown Bicep target scope'
            Explanation = 'targetScope in bylaw.json isn''t a scope Bicep output can target. It sets targetScope in every .bicep file the build writes, as -TargetScope does for one build (ADR-0064). Bicep fixes a file''s target scope when it compiles, so it can''t be a parameter of the file.'
            Fix         = 'Set targetScope to "managementGroup", the default, or "subscription", spelled as -TargetScope spells it.'
            Example     = @'
{
  "format": "Bicep",
  "targetScope": "subscription"
}
'@
            Adr         = '0064'
        }
        @{
            Code        = 'BYL5016'
            Severity    = 'Error'
            Title       = 'No relative path for a Bicep module'
            Explanation = 'A Bicep initiative deploys each of its policies from the build as a module, by the path from the initiative''s file to the policy''s (ADR-0064). Bicep takes only a relative path there, and there is none between two folders on different drives, such as -OutputPath on C: and -InitiativeOutputPath on D:. Nothing is written.'
            Fix         = 'Put -OutputPath and -InitiativeOutputPath, or initiativeOutputPath in bylaw.json, on the same drive.'
            Example     = @'
Build-Bylaw ./policies -OutputPath ./out/policies -InitiativeOutputPath ./out/initiatives -Format Bicep
'@
            Adr         = '0064'
        }
        @{
            Code        = 'BYL5020'
            Severity    = 'Error'
            Title       = 'Name used twice in the build'
            Explanation = 'Policy and initiative names become definition names and file names, so they must be unique across the build, ignoring case, policies and initiatives together. The message gives the first one.'
            Fix         = 'Rename one of them.'
            Adr         = '0013'
        }
        @{
            Code        = 'BYL5021'
            Severity    = 'Warning'
            Title       = 'File with no definitions'
            Explanation = 'A .bylaw.ps1 file ran without declaring any Policy or Initiative. It may be a helper file, or the blocks may be missing.'
            Fix         = 'Add the definitions, or give a helper file another extension, such as .ps1, and dot-source it.'
            Adr         = '0013'
        }
        @{
            Code        = 'BYL5030'
            Severity    = 'Warning'
            Title       = 'Output file not produced by this build'
            Explanation = 'The output folder has a .json file that this build didn''t write, usually from a policy that has since been renamed or removed. Bylaw never deletes output. With "fileSuffix": true in bylaw.json, only .policy.json and .initiative.json files are checked, so other JSON in the folder is left alone.'
            Fix         = 'Delete the file if its policy or initiative is gone.'
            Adr         = '0011'
        }
        @{
            Code        = 'BYL5040'
            Severity    = 'Error'
            Title       = 'Path not found'
            Explanation = 'A path given to Build-Bylaw -Path doesn''t exist.'
            Fix         = 'Correct the path. -Path takes files and folders, and folders are searched for *.bylaw.ps1 files.'
            Adr         = '0013'
        }
        @{
            Code        = 'BYL5041'
            Severity    = 'Error'
            Title       = 'Output folder can''t be used'
            Explanation = 'An output folder given to Build-Bylaw or ConvertTo-Bylaw, with -OutputPath, -InitiativeOutputPath or the settings file''s initiativeOutputPath, is an existing file, is on a drive that doesn''t exist, or isn''t a valid path. It is checked before anything is compiled or converted, so nothing is written. A folder that doesn''t exist yet is fine: it is created. In restricted mode, an initiativeOutputPath in the settings file that isn''t under the project root, the folder holding bylaw.json, is refused the same way, since a pull request can change the file (ADR-0047). -OutputPath and -InitiativeOutputPath aren''t limited.'
            Fix         = 'Give a folder, or the path of one to create, on a drive that exists. A relative path is relative to the current location. In restricted mode, keep initiativeOutputPath under the folder holding bylaw.json, or give -InitiativeOutputPath.'
            Adr         = '0013'
        }
        @{
            Code        = 'BYL5050'
            Severity    = 'Warning'
            Title       = 'bylaw-suppress comment that can''t apply'
            Explanation = 'A # bylaw-suppress comment has no reason, names something that isn''t a Bylaw diagnostic code, or has no line of code after it to apply to, so it suppresses nothing (ADR-0054).'
            Fix         = 'Write the codes, a colon, then the reason, at the end of the line the diagnostic points to, or on its own line directly above it.'
            Example     = @'
# bylaw-suppress BYL3041: denies every public IP address, by design
Resource 'Microsoft.Network/publicIPAddresses'
'@
            Adr         = '0054'
        }
        @{
            Code        = 'BYL5051'
            Severity    = 'Information'
            Title       = 'bylaw-suppress comment that suppressed nothing'
            Explanation = 'A # bylaw-suppress comment named a code that didn''t occur at the line it applies to, in a build where every file compiled. The diagnostic may have been fixed, the comment may be on the wrong line, or the code may be retired, which the message says. Information, so a stale comment is found without failing anything (ADR-0054).'
            Fix         = 'Remove the comment, or move it to the line the diagnostic points to, or the line above it.'
            Adr         = '0054'
        }
        @{
            Code        = 'BYL5052'
            Severity    = 'Warning'
            Title       = 'Error named in a suppression'
            Explanation = 'A # bylaw-suppress comment or bylaw.json''s suppress names an error that occurred. An error is something Azure rejects or Bylaw can''t compile, so it is always reported, and the build fails (ADR-0054).'
            Fix         = 'Fix the error, and remove its code from the suppression.'
            Adr         = '0054'
        }
        @{
            Code        = 'BYL5053'
            Severity    = 'Information'
            Title       = 'Retired code in suppress'
            Explanation = 'bylaw.json''s suppress names a code that is retired: Bylaw no longer reports it, so the entry suppresses nothing. A retired code keeps its number, which is never given to another check, and its page says when and why it was retired. Information, so an upgrade that retires a code fails no build (ADR-0054).'
            Fix         = 'Remove the code from suppress.'
            Adr         = '0054'
        }
    )
}
