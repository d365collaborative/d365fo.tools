BeforeDiscovery {
    $excludeCommands = @(
          'Invoke-D365SCDPBundleInstall'
        , 'Test-D365Command'
        , 'Test-PathExists'
    )

    $excludeParameters = @(
        'EnableException'
        , 'TrustedConnection'
        , 'Force'
        , 'Temporary'
        , 'OutputCommandOnly'
        , 'ShowOriginalProgress'
        , 'OutputAsHashtable'
        , 'LogPath'
        , 'FailOnErrorMessage'
    )

    $commandsRaw = Get-Command -Module d365fo.tools

    if ($excludeCommands.Count -gt 0) {
        $commands = $commandsRaw | Select-String -Pattern $excludeCommands -SimpleMatch -NotMatch

    }
    else {
        $commands = $commandsRaw
    }

    # Pester 5+ reads this file twice and a test body sees nothing this pass assigned, so whether a
    # parameter appears in an example is worked out here and handed to the test as data. It used to
    # be a variable set in the Describe body, which the test then read as $null.
    $commandCases = foreach ( $commandName in $commands) {
        if ($commandName -notlike "*d365*") {
            continue
        }

        # command to be tested

        # get all examples from the help
        $examples = Get-Help $commandName -Examples

        $parameters = (Get-Help $commandName -Full).parameters

        $parameterCases = foreach ($parm in $parameters.parameter) {
            if ($parm.defaultValue -ne "False") { continue }

            $parmName = $parm.name

            if ($parmName -in $excludeParameters) { continue }

            $res = $false

            foreach ($exampleObject in $examples.Examples.Example) {
                if ($res) { continue }

                $example = $exampleObject.Code -replace "`n.*" -replace "PS C:\\>"

                $res = $example -match "-$parmName( *|\:)"
            }

            @{ ParmName = $parmName; Res = $res }
        }

        if ($parameterCases) {
            @{ CommandName = "$commandName"; Parameters = @($parameterCases) }
        }
    }
}

# make a describe block that will contain tests for this
Describe "Parameters without default vaules from <CommandName>" -ForEach $commandCases {

    It "<ParmName> is present in an example" -ForEach $Parameters {
        $Res | Should -BeTrue
    }
}
