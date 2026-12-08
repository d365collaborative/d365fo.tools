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

# A failed container (a file that does not load) and a failed block (a BeforeAll or AfterAll that
# throws) never show up in $result.Tests, so the counts in the gate below would have no matching
# row in the report and the suite would say only that a number of things failed. These two
# functions turn each of them into a row. A block failure also marks its container as not passed,
# with no error of its own, so the error record is what decides whether a row is written, not
# the Passed property.
function Get-FailedContainerRow ($Container) {
	if (-not $Container.ErrorRecord) { return }
	[pscustomobject]@{
		Describe = "Container did not run"
		Context  = "$($Container.Item)"
		Name     = "It <none, the file failed to load>"
		Result   = "Failed"
		Message  = (@($Container.ErrorRecord | ForEach-Object { $_.Exception.Message })) -join " | "
	}
}

function Get-FailedBlockRow ($Block, $Path = @()) {
	$here = @($Path) + @($Block.ExpandedName)
	if ($Block.ErrorRecord) {
		[pscustomobject]@{
			Describe = $here | Select-Object -First 1
			Context  = ($here | Select-Object -Skip 1) -join " > "
			Name     = "It <none, the block setup or teardown failed>"
			Result   = "Failed"
			Message  = (@($Block.ErrorRecord | ForEach-Object { $_.Exception.Message })) -join " | "
		}
	}
	foreach ($child in @($Block.Blocks)) { Get-FailedBlockRow -Block $child -Path $here }
}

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
			foreach ($container in @($result.Containers)) {
				$testresults += @(Get-FailedContainerRow -Container $container)
				foreach ($block in @($container.Blocks)) { $testresults += @(Get-FailedBlockRow -Block $block) }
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
			foreach ($container in @($result.Containers)) {
				$testresults += @(Get-FailedContainerRow -Container $container)
				foreach ($block in @($container.Blocks)) { $testresults += @(Get-FailedBlockRow -Block $block) }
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
