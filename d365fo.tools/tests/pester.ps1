param (
	$TestGeneral = $true,
	
	$TestFunctions = $true,
	
	[ValidateSet('None', 'Normal', 'Detailed', 'Diagnostic')]
	$Show = "None",
	
	$Include = "*",
	
	$Exclude = ""
)

Write-PSFMessage -Level Important -Message "Starting Tests"

Write-PSFMessage -Level Important -Message "Importing Module"

Remove-Module d365fo.tools -ErrorAction Ignore
Import-Module "$PSScriptRoot\..\d365fo.tools.psd1"
Import-Module "$PSScriptRoot\..\d365fo.tools.psm1" -Force

Write-PSFMessage -Level Important -Message "Creating test result folder"
$null = New-Item -Path "$PSScriptRoot\..\.." -Name TestResults -ItemType Directory -Force

$totalFailed = 0
$totalRun = 0

$testresults = @()

#region Run General Tests
if ($TestGeneral) {
	Write-PSFMessage -Level Important -Message "Modules imported, proceeding with general tests"
	foreach ($file in (Get-ChildItem "$PSScriptRoot\general" -Filter "*.Tests.ps1")) {
	
		if ($file.Name -notlike $Include) { continue }
		if ($file.Name -like $Exclude) { continue }

		Write-PSFMessage -Level Significant -Message "  Executing <c='em'>$($file.Name)</c>"
		$TestOuputFile = Join-Path "$PSScriptRoot\..\..\TestResults" "TEST-$($file.BaseName).xml"

		# Pester 5 replaced -Script, -Show, -OutputFile and -OutputFormat with a configuration
		# object, and Pester 6 removed them.
		$configuration = New-PesterConfiguration
		$configuration.Run.Path = $file.FullName
		$configuration.Run.PassThru = $true
		$configuration.Output.Verbosity = $Show
		$configuration.TestResult.Enabled = $true
		$configuration.TestResult.OutputPath = $TestOuputFile
		$configuration.TestResult.OutputFormat = 'NUnitXml'

		$results = Invoke-Pester -Configuration $configuration
		foreach ($result in $results) {
			$totalRun += $result.TotalCount
			# FailedCount counts tests that ran and failed. A test file that does not parse, and a
			# BeforeAll or AfterAll that throws, leave it at 0, so the block and container counts have
			# to be in the gate as well or a suite that never ran reports no failures.
			$totalFailed += $result.FailedCount + $result.FailedBlocksCount + $result.FailedContainersCount
			$result.Tests | Where-Object { $_.Result -ne 'Passed' } | ForEach-Object {
				$blockPath = @()
				$block = $_.Block
				while ($block -and $block.Parent) { $blockPath = @($block.ExpandedName) + $blockPath; $block = $block.Parent }

				$testresults += [pscustomobject]@{
					Describe = $blockPath | Select-Object -First 1
					Context  = ($blockPath | Select-Object -Skip 1) -join ' > '
					Name     = "It $($_.ExpandedName)"
					Result   = $_.Result
					Message  = ($_.ErrorRecord | Select-Object -First 1).Exception.Message
				}
			}
		}
	}
}
#endregion Run General Tests

#region Test Commands
if ($TestFunctions) {
	Write-PSFMessage -Level Important -Message "Proceeding with individual tests"
	foreach ($file in (Get-ChildItem "$PSScriptRoot\functions" -Recurse -File -Filter "*Tests.ps1")) {
	
		if ($file.Name -notlike $Include) { continue }
		if ($file.Name -like $Exclude) { continue }
	
		Write-PSFMessage -Level Significant -Message "  Executing $($file.Name)"
		$TestOuputFile = Join-Path "$PSScriptRoot\..\..\TestResults" "TEST-$($file.BaseName).xml"

		$configuration = New-PesterConfiguration
		$configuration.Run.Path = $file.FullName
		$configuration.Run.PassThru = $true
		$configuration.Output.Verbosity = $Show
		$configuration.TestResult.Enabled = $true
		$configuration.TestResult.OutputPath = $TestOuputFile
		$configuration.TestResult.OutputFormat = 'NUnitXml'

		$results = Invoke-Pester -Configuration $configuration
		foreach ($result in $results) {
			$totalRun += $result.TotalCount
			# FailedCount counts tests that ran and failed. A test file that does not parse, and a
			# BeforeAll or AfterAll that throws, leave it at 0, so the block and container counts have
			# to be in the gate as well or a suite that never ran reports no failures.
			$totalFailed += $result.FailedCount + $result.FailedBlocksCount + $result.FailedContainersCount
			$result.Tests | Where-Object { $_.Result -ne 'Passed' } | ForEach-Object {
				$blockPath = @()
				$block = $_.Block
				while ($block -and $block.Parent) { $blockPath = @($block.ExpandedName) + $blockPath; $block = $block.Parent }

				$testresults += [pscustomobject]@{
					Describe = $blockPath | Select-Object -First 1
					Context  = ($blockPath | Select-Object -Skip 1) -join ' > '
					Name     = "It $($_.ExpandedName)"
					Result   = $_.Result
					Message  = ($_.ErrorRecord | Select-Object -First 1).Exception.Message
				}
			}
		}
	}
}
#endregion Test Commands

$testresults | Sort-Object Describe, Context, Name, Result, Message | Format-List

if ($totalFailed -eq 0) { Write-PSFMessage -Level Critical -Message "All <c='em'>$totalRun</c> tests executed without a single failure!" }
else { Write-PSFMessage -Level Critical -Message "<c='em'>$totalFailed tests</c> out of <c='sub'>$totalRun</c> tests failed!" }

if ($totalFailed -gt 0) {
	throw "$totalFailed / $totalRun tests failed!"
}
