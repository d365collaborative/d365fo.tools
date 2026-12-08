param (
	$TestPublic = $true,
	
	$TestInternal = $true,
	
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

#region Run Public PSScriptAnalyzer Tests
if ($TestPublic) {
	Write-PSFMessage -Level Important -Message "Modules imported, proceeding with general tests"
	$file = Get-Item "$PSScriptRoot\general\PSScriptAnalyzer.Tests.ps1"

	Write-PSFMessage -Level Significant -Message "  Executing <c='em'>$($file.Name)</c>"
	$TestOuputFile = Join-Path "$PSScriptRoot\..\..\TestResults" "TEST-$($file.BaseName).xml"

	# -Script took a hashtable with Parameters to pass arguments to the test file. Pester 5
	# replaced that with a container, and Pester 6 removed -Script.
	$configuration = New-PesterConfiguration
	$configuration.Run.Container = New-PesterContainer -Path $file.FullName -Data @{ CommandPath = "$PSScriptRoot\..\functions" }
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

#endregion Run Public PSScriptAnalyzer Tests

#region Run Internal PSScriptAnalyzer Tests
if ($TestInternal) {
	Write-PSFMessage -Level Important -Message "Modules imported, proceeding with general tests"
	$file = Get-Item "$PSScriptRoot\general\PSScriptAnalyzer.Tests.ps1"

	Write-PSFMessage -Level Significant -Message "  Executing <c='em'>$($file.Name)</c>"
	$TestOuputFile = Join-Path "$PSScriptRoot\..\..\TestResults" "TEST-$($file.BaseName).xml"

	# -Script took a hashtable with Parameters to pass arguments to the test file. Pester 5
	# replaced that with a container, and Pester 6 removed -Script.
	$configuration = New-PesterConfiguration
	$configuration.Run.Container = New-PesterContainer -Path $file.FullName -Data @{ CommandPath = "$PSScriptRoot\..\internal\functions" }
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
#endregion Run Internal PSScriptAnalyzer Tests

$testresults | Sort-Object Describe, Context, Name, Result, Message | Format-List

if ($totalFailed -eq 0) { Write-PSFMessage -Level Critical -Message "All <c='em'>$totalRun</c> tests executed without a single failure!" }
else { Write-PSFMessage -Level Critical -Message "<c='em'>$totalFailed tests</c> out of <c='sub'>$totalRun</c> tests failed!" }

if ($totalFailed -gt 0) {
	throw "$totalFailed / $totalRun tests failed!"
}
