BeforeDiscovery {
    $excludeCommands = @(
        "Import-ModuleFile"
        , "Get-DeepClone"
        , "Test-TrustedConnection"
        , "Select-DefaultView"
        , 'QueryDataSourceRecursion'
        , 'Get-AxDataEntities'
    )

    # These commands cannot be tested with the generic approach below.
    # They are tested by Help.Example.Separate.Tests.ps1 with a more custom approach.
    $separateExampleTestCommands = @(
        'Get-D365LcsApiToken'
    )

    $commandsRaw = Get-Command -Module d365fo.tools
    $excludedCommands = @($excludeCommands + $separateExampleTestCommands)

    if ($excludedCommands.Count -gt 0) {
        $commands = $commandsRaw | Select-String -Pattern $excludedCommands -SimpleMatch -NotMatch

    } else {
        $commands = $commandsRaw
    }

    # Pester 5+ reads this file twice, once to find out which tests exist and once to run them, and
    # a test body sees nothing the discovery pass assigned. The examples used to be read in the
    # Describe body, and the command name and the example text used to be loop variables, so by the
    # time a test ran, Mock had no command name and Invoke-Expression had nothing to invoke. They
    # are collected here and handed to the tests as data instead.
    $commandCases = foreach ($commandName in $commands) {
        # get all examples from the help
        $examples = Get-Help $commandName -Examples

        # @() on purpose. The original piped into ForEach-Object, and a null pipeline input runs the
        # block once with $_ as null, which is what produced the one skipped "Example - " test for
        # each command that has no examples at all. A foreach statement over $null runs zero times,
        # so without @() eleven of those tests disappear.
        $cases = foreach ($rawExample in @($examples.Examples.Example)) {
            # examples have different format,
            # at least the ones I used that MS provided
            # so you need to either standardize them,
            # or provide some hints about what to do
            # such as putting the code first
            # followed by
            #   #output: the desired output

            # here I am simply taking the first line and removing 'PS C:\>'
            # which makes some of the tests fail
            $example = $rawExample.Code -replace "`n.*" -replace "PS C:\\>"

            if ( ($example -like "*|*" ) -or (-not ($example -match $commandName)) -or ($example -like "*).*")) {
                @{ CommandName = "$commandName"; Example = $example; VarAssignment = ''; Skipped = $true }
            } elseif ($example -match '(?<=^(([^"|^'']\*(?<!\\)"[^"|^'']\*(?<!\\)"[^"|^'']\*)\*|[^"|^'']*))=') {
                @{ CommandName = "$commandName"; Example = $example; VarAssignment = ($example -split "=")[0]; Skipped = $false }
            } else {
                @{ CommandName = "$commandName"; Example = $example; VarAssignment = ''; Skipped = $false }
            }
        }

        @{ CommandName = "$commandName"; Cases = @($cases) }
    }
}

BeforeAll {
    # Several commands take a parameter typed with an enum the module declares internally, so the
    # mocked call has to bind against a type of that name. This file used to declare a PowerShell
    # enum at file level, which worked on Pester 4 because the test body ran in the same scope. On
    # Pester 5+ the mock Pester generates is bound in a scope that cannot see it, and calling the
    # example failed with "Unable to find type [LcsAssetFileType]". Add-Type makes it a real .NET
    # type, which resolves everywhere.
    if (-not ([System.Management.Automation.PSTypeName]'LcsAssetFileType').Type) {
        Add-Type -TypeDefinition @'
public enum LcsAssetFileType
{
    Model = 1,
    ProcessDataPackage = 4,
    SoftwareDeployablePackage = 10,
    GERConfiguration = 12,
    DataPackage = 15,
    PowerBIReportModel = 19
}
'@
    }
}

# make a describe block that will contain tests for this
Describe "Examples from <CommandName>" -ForEach $commandCases {

    $skippedCases = @($Cases | Where-Object { $_.Skipped })
    $runCases = @($Cases | Where-Object { -not $_.Skipped })

    if ($skippedCases.Count -gt 0) {
        It "Example - <Example>" -ForEach $skippedCases -Skip { $true }
    }

    if ($runCases.Count -gt 0) {
        # for every example we want a single It block
        It "Example - <Example>" -ForEach $runCases {
            # mock the tested command so we don't actually do anything
            # because it can be unsafe and we don't have the environment setup
            # (so the only thing we are testing is that the code is semantically
            # correct and provides all the needed params)
            Mock $CommandName {
                # I am returning true here,
                # but some of the examples drill down to the returned object
                # so in strict mode we would fail
                $true
            }

            # an example that assigns to a variable has the assignment appended, so the value and
            # not the assignment is what comes back
            $exampleExtended = if ($VarAssignment) { "$Example;$VarAssignment" } else { $Example }

            # here simply invoke the example
            $result = Invoke-Expression $exampleExtended
            # and check that we got result from the mock
            $result | Should -BeTrue
        }
    }
}
