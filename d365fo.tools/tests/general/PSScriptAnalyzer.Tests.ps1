[CmdletBinding()]
Param (
	[switch]
	$SkipTest,
	
	[string[]]
	$CommandPath = @("$PSScriptRoot\..\..\functions", "$PSScriptRoot\..\..\internal\functions")
)

if ($SkipTest) { return }

BeforeDiscovery {
	# Pester 5+ reads a test file twice, once to find out which tests exist and once to run them.
	# The file list and the rule list decide which tests exist, so they belong in this pass.
	$commandFiles = Get-ChildItem -Path $CommandPath -Recurse -Filter "*.ps1" | ForEach-Object { @{ File = $_ } }
	$scriptAnalyzerRules = Get-ScriptAnalyzerRule | Select-Object -ExpandProperty RuleName
}

Describe 'Invoking PSScriptAnalyzer against commandbase' {
	
	Context "Analyzing <File.BaseName>" -ForEach $commandFiles {
		
		BeforeAll {
			# This has to run in the run pass. A variable assigned in a Context body is not visible
			# to the tests on Pester 5+, so $analysis used to be $null by the time a test read it,
			# and "$analysis.RuleName -contains $rule" was then $null -contains $null, which is
			# $true. Every one of the 24000 tests took the branch that reports a finding.
			$analysis = Invoke-ScriptAnalyzer -Path $File.FullName -ExcludeRule PSAvoidTrailingWhitespace, PSShouldProcess, PSReviewUnusedParameter
		}
		
		It "Should pass <_>" -ForEach $scriptAnalyzerRules {
			$analysis | Where-Object RuleName -EQ $_ | Should -BeNullOrEmpty
		}
	}
}
