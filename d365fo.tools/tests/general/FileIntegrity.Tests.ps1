$moduleRoot = (Resolve-Path "$PSScriptRoot\..\..").Path

. "$PSScriptRoot\FileIntegrity.Exceptions.ps1"

function Get-FileEncoding {
    <#
	.SYNOPSIS
		Tests a file for encoding.
	
	.DESCRIPTION
		Tests a file for encoding.
	
	.PARAMETER Path
		The file to test
#>
    [CmdletBinding()]
    Param (
        [Parameter(Mandatory = $True, ValueFromPipelineByPropertyName = $True)]
        [Alias('FullName')]
        [string]
        $Path
    )
	
    [byte[]]$byte = get-content -Encoding byte -ReadCount 4 -TotalCount 4 -Path $Path
	
    if ($byte[0] -eq 0xef -and $byte[1] -eq 0xbb -and $byte[2] -eq 0xbf) { 'UTF8' }
    elseif ($byte[0] -eq 0xfe -and $byte[1] -eq 0xff) { 'Unicode' }
    elseif ($byte[0] -eq 0 -and $byte[1] -eq 0 -and $byte[2] -eq 0xfe -and $byte[3] -eq 0xff) { 'UTF32' }
    elseif ($byte[0] -eq 0x2b -and $byte[1] -eq 0x2f -and $byte[2] -eq 0x76) { 'UTF7' }
    else { 'Unknown' }
}

# Pester 5+ reads this file twice, once to find out which tests exist and once to run them. The
# file lists decide which tests exist, so they are built here and handed to the tests as data.
# Get-FileEncoding is defined above for this pass and again in BeforeAll for the run pass, because
# a function defined at file level is not available to a test body.
BeforeDiscovery {
    $moduleRoot = (Resolve-Path "$PSScriptRoot\..\..").Path
    . "$PSScriptRoot\FileIntegrity.Exceptions.ps1"

    $scriptFiles = Get-ChildItem -Path $moduleRoot -Recurse -Filter "*.ps1" | Where-Object FullName -NotLike "$moduleRoot\tests\*" | ForEach-Object {
        @{ File = $_; Name = $_.FullName.Replace("$moduleRoot\", '') }
    }

    # One case per file and banned command, skipping the files that are allowed to use it.
    $bannedCommandCases = foreach ($case in $scriptFiles) {
        foreach ($command in $global:BannedCommands) {
            if ($global:MayContainCommand["$command"] -notcontains $case.File.Name) {
                @{ File = $case.File; Name = $case.Name; Command = $command }
            }
        }
    }

    $helpFiles = Get-ChildItem -Path $moduleRoot -Recurse -Filter "*.help.txt" | Where-Object FullName -NotLike "$moduleRoot\tests\*" | ForEach-Object {
        @{ File = $_; Name = $_.FullName.Replace("$moduleRoot\", '') }
    }
}

BeforeAll {
    . "$PSScriptRoot\FileIntegrity.Exceptions.ps1"

    function Get-FileEncoding {
        [CmdletBinding()]
        Param (
            [Parameter(Mandatory = $True, ValueFromPipelineByPropertyName = $True)]
            [Alias('FullName')]
            [string]
            $Path
        )

        [byte[]]$byte = get-content -Encoding byte -ReadCount 4 -TotalCount 4 -Path $Path

        if ($byte[0] -eq 0xef -and $byte[1] -eq 0xbb -and $byte[2] -eq 0xbf) { 'UTF8' }
        elseif ($byte[0] -eq 0xfe -and $byte[1] -eq 0xff) { 'Unicode' }
        elseif ($byte[0] -eq 0 -and $byte[1] -eq 0 -and $byte[2] -eq 0xfe -and $byte[3] -eq 0xff) { 'UTF32' }
        elseif ($byte[0] -eq 0x2b -and $byte[1] -eq 0x2f -and $byte[2] -eq 0x76) { 'UTF7' }
        else { 'Unknown' }
    }
}

Describe "Verifying integrity of module files" {
    Context "Validating PS1 Script files" {
        It "[<Name>] Should have UTF8 encoding" -ForEach $scriptFiles {
            Get-FileEncoding -Path $File.FullName | Should -Be 'UTF8'
        }
		
        It "[<Name>] Should have no trailing space" -ForEach $scriptFiles {
            ($File | Select-String "\s$" | Where-Object { $_.Line.Trim().Length -gt 0}).LineNumber | Should -BeNullOrEmpty
        }
		
        # The parse used to happen in the Context body, so $parseErrors and $tokens were $null by
        # the time a test read them. It happens in the test now, once per test.
        It "[<Name>] Should have no syntax errors" -ForEach $scriptFiles {
            $tokens = $null
            $parseErrors = $null
            $null = [System.Management.Automation.Language.Parser]::ParseFile($File.FullName, [ref]$tokens, [ref]$parseErrors)

            $parseErrors | Should -Be $Null
        }
		
        It "[<Name>] Should not use <Command>" -ForEach $bannedCommandCases {
            $tokens = $null
            $parseErrors = $null
            $null = [System.Management.Automation.Language.Parser]::ParseFile($File.FullName, [ref]$tokens, [ref]$parseErrors)

            $tokens | Where-Object Text -EQ $Command | Should -BeNullOrEmpty
        }
		
        It "[<Name>] Should not contain aliases" -ForEach $scriptFiles {
            $tokens = $null
            $parseErrors = $null
            $null = [System.Management.Automation.Language.Parser]::ParseFile($File.FullName, [ref]$tokens, [ref]$parseErrors)

            if ($global:MayContainAlias -notcontains $File.Name) {
                $tokens | Where-Object TokenFlags -eq CommandName | Where-Object { Test-Path "alias:\$($_.Text)" } | Measure-Object | Select-Object -ExpandProperty Count | Should -Be 0
            }
        }
    }
	
    Context "Validating help.txt help files" {
        It "[<Name>] Should have UTF8 encoding" -ForEach $helpFiles {
            Get-FileEncoding -Path $File.FullName | Should -Be 'UTF8'
        }
		
        It "[<Name>] Should have no trailing space" -ForEach $helpFiles {
            ($File | Select-String "\s$" | Where-Object { $_.Line.Trim().Length -gt 0 } | Measure-Object).Count | Should -Be 0
        }
    }
}
