<#
    .NOTES
        The original test this is based upon was written by June Blender.
		After several rounds of modifications it stands now as it is, but the honor remains hers.

		Thank you June, for all you have done!

    .DESCRIPTION
		This test evaluates the help for all commands in a module.

	.PARAMETER SkipTest
		Disables this test.
	
	.PARAMETER CommandPath
		List of paths under which the script files are stored.
		This test assumes that all functions have their own file that is named after themselves.
		These paths are used to search for commands that should exist and be tested.
		Will search recursively and accepts wildcards, make sure only functions are found

	.PARAMETER ModuleName
		Name of the module to be tested.
		The module must already be imported

	.PARAMETER ExceptionsFile
		File in which exceptions and adjustments are configured.
		In it there should be two arrays and a hashtable defined:
			$global:FunctionHelpTestExceptions
			$global:HelpTestEnumeratedArrays
			$global:HelpTestSkipParameterType
		These can be used to tweak the tests slightly in cases of need.
		See the example file for explanations on each of these usage and effect.
#>
[CmdletBinding()]
Param (
	[switch]
	$SkipTest,
	
	[string[]]
	$CommandPath,
	
	[string]
	$ModuleName = "d365fo.tools",
	
	[string]
	$ExceptionsFile
)
if ($SkipTest) { return }

# A test file declared with [CmdletBinding()] has its parameter defaults evaluated in the scope that
# dot-sources it. Pester 4 called the test file, Pester 5 and 6 dot-source it into a scope inside the
# Pester module, so on Windows PowerShell a default built from $PSScriptRoot resolves against the
# Pester module folder. Filling the paths in here, at the top level of the file, gives the same
# values on both editions. Reported as pester/Pester#3130.
if (-not $CommandPath) { $CommandPath = @("$PSScriptRoot\..\..\functions", "$PSScriptRoot\..\..\internal\functions") }
if (-not $ExceptionsFile) { $ExceptionsFile = "$PSScriptRoot\Help.Exceptions.ps1" }

BeforeDiscovery {
    . $ExceptionsFile

    $includedNames = (Get-ChildItem $CommandPath -Recurse -File | Where-Object Name -like "*.ps1").BaseName
    # Workflow is not a value of CommandTypes on PowerShell 7 and this module exports none, so
    # asking for it stops the whole file from loading there with a parameter binding error.
    $commands = Get-Command -Module (Get-Module $ModuleName) -CommandType Cmdlet, Function | Where-Object Name -in $includedNames
}

## When testing help, remember that help is cached at the beginning of each session.
## To test, restart session.


foreach ($command in $commands) {
    $commandName = $command.Name
    
    # Skip all functions that are on the exclusions list
    if ($global:FunctionHelpTestExceptions -contains $commandName) { continue }
    
    # The module-qualified command fails on Microsoft.PowerShell.Archive cmdlets
    $Help = Get-Help $commandName -ErrorAction SilentlyContinue
    $testhelperrors = 0
    $testhelpall = 0
    Describe "Test help for $commandName" {
        
        $testhelpall += 1
        if ($Help.Synopsis -like '*`[`<CommonParameters`>`]*') {
            # If help is not found, synopsis in auto-generated help is the syntax diagram
            It "should not be auto-generated" -ForEach @(@{ Synopsis = $Help.Synopsis }) {
                $Synopsis | Should -Not -BeLike '*`[`<CommonParameters`>`]*'
            }
            $testhelperrors += 1
        }
        
        $testhelpall += 1
        if ([String]::IsNullOrEmpty($Help.Description.Text)) {
            # Should be a description for every function
            It "gets description for $commandName" -ForEach @(@{ Description = $Help.Description }) {
                $Description | Should -Not -BeNullOrEmpty
            }
            $testhelperrors += 1
        }
        
        $testhelpall += 1
        if ([String]::IsNullOrEmpty(($Help.Examples.Example | Select-Object -First 1).Code)) {
            # Should be at least one example
            It "gets example code from $commandName" -ForEach @(@{ Code = ($Help.Examples.Example | Select-Object -First 1).Code }) {
                $Code | Should -Not -BeNullOrEmpty
            }
            $testhelperrors += 1
        }
        
        $testhelpall += 1
        if ([String]::IsNullOrEmpty(($Help.Examples.Example.Remarks | Select-Object -First 1).Text)) {
            # Should be at least one example description
            It "gets example help from $commandName" -ForEach @(@{ Remarks = ($Help.Examples.Example.Remarks | Select-Object -First 1).Text }) {
                $Remarks | Should -Not -BeNullOrEmpty
            }
            $testhelperrors += 1
        }
        
        if ($testhelperrors -eq 0) {
            It "Ran silently $testhelpall tests" -ForEach @(@{ ErrorCount = $testhelperrors }) {
                $ErrorCount | Should -be 0
            }
        }
        
        $testparamsall = 0
        $testparamserrors = 0
        Context "Test parameter help for $commandName" {
            
            # ProgressAction is a common parameter from PowerShell 7.4 on. It is not in the
            # module's comment help, and on PowerShell 7 it is on every command, so without it in
            # this list the file reports two failures for each of the 221 commands.
            $Common = 'Debug', 'ErrorAction', 'ErrorVariable', 'InformationAction', 'InformationVariable', 'OutBuffer', 'OutVariable',
            'PipelineVariable', 'ProgressAction', 'Verbose', 'WarningAction', 'WarningVariable'
            
            $parameters = $command.ParameterSets.Parameters | Sort-Object -Property Name -Unique | Where-Object Name -notin $common
            $parameterNames = $parameters.Name
            $HelpParameterNames = $Help.Parameters.Parameter.Name | Sort-Object -Unique
            foreach ($parameter in $parameters) {
                $parameterName = $parameter.Name
                $parameterHelp = $Help.parameters.parameter | Where-Object Name -EQ $parameterName
                
                $testparamsall += 1
                if ([String]::IsNullOrEmpty($parameterHelp.Description.Text)) {
                    # Should be a description for every parameter
                    It "gets help for parameter: $parameterName : in $commandName" -ForEach @(@{ DescriptionText = $parameterHelp.Description.Text }) {
                        $DescriptionText | Should -Not -BeNullOrEmpty
                    }
                    $testparamserrors += 1
                }
                
                $testparamsall += 1
                # $codeMandatory = $parameter.IsMandatory.toString()
                # if ($parameterHelp.Required -ne $codeMandatory) {
                #     # Required value in Help should match IsMandatory property of parameter
                #     It "help for $parameterName parameter in $commandName has correct Mandatory value" {
                #         $parameterHelp.Required | Should -Be $codeMandatory
                #     }
                #     $testparamserrors += 1
                # }
                
                if ($HelpTestSkipParameterType[$commandName] -contains $parameterName) { continue }
                
                $codeType = $parameter.ParameterType.Name
                
                $testparamsall += 1
                if ($parameter.ParameterType.IsEnum) {
                    # Enumerations often have issues with the typename not being reliably available
                    $names = $parameter.ParameterType::GetNames($parameter.ParameterType)
                    if ($parameterHelp.parameterValueGroup.parameterValue -ne $names) {
                        # Parameter type in Help should match code
                        It "help for $commandName has correct parameter type for $parameterName" -ForEach @(@{ HelpValues = $parameterHelp.parameterValueGroup.parameterValue; Names = $names }) {
                            $HelpValues | Should -be $Names
                        }
                        $testparamserrors += 1
                    }
                }
                elseif ($parameter.ParameterType.FullName -in $HelpTestEnumeratedArrays) {
                    # Enumerations often have issues with the typename not being reliably available
                    $names = [Enum]::GetNames($parameter.ParameterType.DeclaredMembers[0].ReturnType)
                    if ($parameterHelp.parameterValueGroup.parameterValue -ne $names) {
                        # Parameter type in Help should match code
                        It "help for $commandName has correct parameter type for $parameterName" -ForEach @(@{ HelpValues = $parameterHelp.parameterValueGroup.parameterValue; Names = $names }) {
                            $HelpValues | Should -be $Names
                        }
                        $testparamserrors += 1
                    }
                }
                else {
                    # To avoid calling Trim method on a null object.
                    $helpType = if ($parameterHelp.parameterValue) { $parameterHelp.parameterValue.Trim() }
                    if ($helpType -ne $codeType) {
                        # Parameter type in Help should match code
                        It "help for $commandName has correct parameter type for $parameterName" -ForEach @(@{ HelpType = $helpType; CodeType = $codeType }) {
                            $HelpType | Should -be $CodeType
                        }
                        $testparamserrors += 1
                    }
                }
            }
            foreach ($helpParm in $HelpParameterNames) {
                $testparamsall += 1
                if ($helpParm -notin $parameterNames) {
                    # Shouldn't find extra parameters in help.
                    It "finds help parameter in code: $helpParm" -ForEach @(@{ HelpParm = $helpParm; ParameterNames = $parameterNames }) {
                        $HelpParm -in $ParameterNames | Should -Be $true
                    }
                    $testparamserrors += 1
                }
            }
            if ($testparamserrors -eq 0) {
                It "Ran silently $testparamsall tests" -ForEach @(@{ ErrorCount = $testparamserrors }) {
                    $ErrorCount | Should -be 0
                }
            }
        }
    }
}