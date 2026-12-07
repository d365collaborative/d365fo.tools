# Handles testing of help examples that require a more customized approach.

BeforeDiscovery {
    $commands = @(
        'Get-D365LcsApiToken' # Cannot be mocked due to custom attribute.
    )

    # Pester 5+ reads this file twice, once to find out which tests exist and once to run them, and
    # a test body sees nothing the discovery pass assigned. The examples decide which tests exist,
    # so they are read here and the command name and the example text travel as data.
    $commandCases = foreach ($commandName in $commands) {
        $examples = Get-Help $commandName -Examples

        # @() on purpose: a null pipeline input runs ForEach-Object once, which is what the original
        # did for a command with no examples, while a foreach statement over $null runs zero times.
        $cases = foreach ($rawExample in @($examples.Examples.Example)) {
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
    # These were defined at file level, which only runs during discovery in Pester 5+, so the test
    # bodies that call them got "The term 'Initialize-SeparateExampleMocks' is not recognized".
    function Initialize-SeparateExampleMocks {
        param(
            [string] $CommandName
        )

        switch ($CommandName) {
            'Get-D365LcsApiToken' {
                InModuleScope d365fo.tools {
                    $Script:LcsApiClientId = 'default-client-id'
                    $Script:LcsApiLcsApiUri = 'https://lcsapi.lcs.dynamics.com'
                    $Script:AADOAuthEndpoint = 'https://login.microsoftonline.com/common/oauth2/token'
                }

                Mock Invoke-TimeSignal -ModuleName d365fo.tools {}
                Mock Invoke-PasswordGrant -ModuleName d365fo.tools { $true }
            }
            default {
                throw "No separate example test configuration exists for command '$CommandName'."
            }
        }
    }

    function Assert-SeparateExampleMocks {
        param(
            [string] $CommandName
        )

        switch ($CommandName) {
            'Get-D365LcsApiToken' {
                Should -Invoke Invoke-PasswordGrant -ModuleName d365fo.tools -Times 1
            }
            default {
                throw "No separate example assertion exists for command '$CommandName'."
            }
        }
    }
}

Describe 'Dedicated example-backed runtime tests' {
    It 'Get-D365LcsApiToken accepts a plain text password and forwards the expected grant parameters' {
        Mock Invoke-TimeSignal -ModuleName d365fo.tools {}
        Mock Invoke-PasswordGrant -ModuleName d365fo.tools { $true }

        $result = Get-D365LcsApiToken -ClientId 'plain-text-client-id' -Username 'serviceaccount@domain.com' -Password 'TopSecretPassword' -LcsApiUri 'https://lcsapi.lcs.dynamics.com'

        $result | Should -BeTrue
        Should -Invoke Invoke-PasswordGrant -ModuleName d365fo.tools -Times 1 -Exactly -ParameterFilter {
            $Resource -eq 'https://lcsapi.lcs.dynamics.com' -and
            $ClientId -eq 'plain-text-client-id' -and
            $Username -eq 'serviceaccount@domain.com' -and
            $Password -eq 'TopSecretPassword' -and
            $Scope -eq 'openid'
        }
    }

    It 'Get-D365LcsApiToken accepts a SecureString password and forwards the expected grant parameters' {
        Mock Invoke-TimeSignal -ModuleName d365fo.tools {}
        Mock Invoke-PasswordGrant -ModuleName d365fo.tools { $true }

        $securePassword = ConvertTo-SecureString -String 'TopSecretPassword' -AsPlainText -Force
        $result = Get-D365LcsApiToken -ClientId 'secure-string-client-id' -Username 'serviceaccount@domain.com' -Password $securePassword -LcsApiUri 'https://lcsapi.lcs.dynamics.com'

        $result | Should -BeTrue
        Should -Invoke Invoke-PasswordGrant -ModuleName d365fo.tools -Times 1 -Exactly -ParameterFilter {
            $Resource -eq 'https://lcsapi.lcs.dynamics.com' -and
            $ClientId -eq 'secure-string-client-id' -and
            $Username -eq 'serviceaccount@domain.com' -and
            $Password -eq 'TopSecretPassword' -and
            $Scope -eq 'openid'
        }
    }
}

Describe "Examples from <CommandName>" -ForEach $commandCases {

    $skippedCases = @($Cases | Where-Object { $_.Skipped })
    $runCases = @($Cases | Where-Object { -not $_.Skipped })

    if ($skippedCases.Count -gt 0) {
        It "Example - <Example>" -ForEach $skippedCases -Skip { $true }
    }

    if ($runCases.Count -gt 0) {
        It "Example - <Example>" -ForEach $runCases {
            Initialize-SeparateExampleMocks -CommandName $CommandName

            $exampleExtended = if ($VarAssignment) { "$Example;$VarAssignment" } else { $Example }
            $result = Invoke-Expression $exampleExtended

            $result | Should -BeTrue
            Assert-SeparateExampleMocks -CommandName $CommandName
        }
    }
}
