# Pester 5+ reads this file twice, once to find out which tests exist and once to run them. The
# manifest is needed in both passes: here it decides how many "should exist" tests there are, and
# in BeforeAll below the tests read it.
BeforeDiscovery {
	$moduleRoot = (Resolve-Path "$PSScriptRoot\..\..").Path
	$manifest = ((Get-Content "$moduleRoot\d365fo.tools.psd1") -join "`n") | Invoke-Expression

	# Left unwrapped on purpose. A foreach over $null runs zero times, which is what the original
	# did for a manifest entry that is absent, and @() around it would invent a test for $null.
	$formatsToProcess = $manifest.FormatsToProcess
	$typesToProcess = $manifest.TypesToProcess
	$requiredAssemblies = $manifest.RequiredAssemblies
}

Describe "Validating the module manifest" {
	
	BeforeAll {
		$moduleRoot = (Resolve-Path "$PSScriptRoot\..\..").Path
		$manifest = ((Get-Content "$moduleRoot\d365fo.tools.psd1") -join "`n") | Invoke-Expression
		[version]$moduleVersion = Get-Item "$moduleRoot\d365fo.tools.psm1" | Select-String -Pattern '\$script:ModuleVersion = "(.*?)"' | ForEach-Object { $_.Matches[0].Groups[1].Value }
	}
	
	Context "Basic resources validation" {
		
		BeforeAll {
			$files = Get-ChildItem "$moduleRoot\functions" -Recurse -File -Filter "*.ps1"
		}
		
		It "Exports all functions in the public folder" {
			
			$functions = (Compare-Object -ReferenceObject $files.BaseName -DifferenceObject $manifest.FunctionsToExport | Where-Object SideIndicator -Like '<=').InputObject
			$functions | Should -BeNullOrEmpty
		}
		It "Exports no function that isn't also present in the public folder" {
			$functions = (Compare-Object -ReferenceObject $files.BaseName -DifferenceObject $manifest.FunctionsToExport | Where-Object SideIndicator -Like '=>').InputObject
			$functions | Should -BeNullOrEmpty
		}
		
		It "Exports none of its internal functions" {
			$files = Get-ChildItem "$moduleRoot\internal\functions" -Recurse -File -Filter "*.ps1"
			$files | Where-Object BaseName -In $manifest.FunctionsToExport | Should -BeNullOrEmpty
		}
		
		It "Has the same version as the psm1 file" {
			([version]$manifest.ModuleVersion) | Should -Be $moduleVersion
		}
	}
	
	Context "Individual file validation" {
		It "The root module file exists" {
			Test-Path "$moduleRoot\$($manifest.RootModule)" | Should -Be $true
		}
		
		if ($formatsToProcess) {
			It "The file <_> should exist" -ForEach $formatsToProcess {
				Test-Path "$moduleRoot\$_" | Should -Be $true
			}
		}
		
		if ($typesToProcess) {
			It "The file <_> should exist" -ForEach $typesToProcess {
				Test-Path "$moduleRoot\$_" | Should -Be $true
			}
		}
		
		if ($requiredAssemblies) {
			It "The file <_> should exist" -ForEach $requiredAssemblies {
				Test-Path "$moduleRoot\$_" | Should -Be $true
			}
		}
	}
}
