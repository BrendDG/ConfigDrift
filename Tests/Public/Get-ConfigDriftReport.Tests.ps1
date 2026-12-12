BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    # Maakt voor elke opgegeven toestand één bevinding.
    function New-TestFinding {
        param([string[]]$State, [string]$ComputerName = 'web1', [string]$Type = 'Registry')
        foreach ($singleState in $State) {
            [pscustomobject]@{ ComputerName = $ComputerName; Type = $Type; State = $singleState }
        }
    }
}

Describe 'Get-ConfigDriftReport' {
    Context 'met een scan' {
        BeforeEach {
            Mock -CommandName 'Invoke-ConfigDriftScan' -ModuleName 'ConfigDrift' -MockWith {
                New-TestFinding -State 'Compliant', 'Drifted'
            }
            # Het nagebootste wachtwoord gaat nergens heen: de scan is nagebootst.
            $credential = [pscredential]::new('Administrator', [securestring]::new())
        }

        It 'scant en geeft één rapport terug, met de bevindingen erin' {
            $report = Get-ConfigDriftReport -Path 'lab.psd1' -Credential $credential

            @($report) | Should -HaveCount 1
            $report.CompliancePercentage | Should -Be 50
            $report.Findings.State | Should -Be @('Compliant', 'Drifted')
        }

        It 'geeft pad, credential en limiet door aan de scan' {
            $null = Get-ConfigDriftReport -Path 'lab.psd1' -Credential $credential -ThrottleLimit 3

            $invokeParameters = @{ CommandName = 'Invoke-ConfigDriftScan'; ModuleName = 'ConfigDrift' }
            Should -Invoke @invokeParameters -Times 1 -Exactly -ParameterFilter {
                $Path -eq 'lab.psd1' -and $Credential.UserName -eq 'Administrator' -and $ThrottleLimit -eq 3
            }
        }

        It 'scant niet opnieuw als er bevindingen meegegeven worden' {
            $null = New-TestFinding -State 'Compliant' | Get-ConfigDriftReport

            Should -Invoke -CommandName 'Invoke-ConfigDriftScan' -ModuleName 'ConfigDrift' -Times 0 -Exactly
        }

        It 'weigert een limiet van <_>' -ForEach 0, 65 {
            { Get-ConfigDriftReport -Path 'lab.psd1' -Credential $credential -ThrottleLimit $_ } | Should -Throw
        }
    }

    It 'telt de bevindingen per toestand' {
        $findings = New-TestFinding -State 'Compliant', 'Compliant', 'Drifted', 'Missing', 'Unexpected', 'Error'

        $report = Get-ConfigDriftReport -Finding $findings

        $report.Total | Should -Be 6
        $report.Compliant | Should -Be 2
        $report.Drifted | Should -Be 1
        $report.Missing | Should -Be 1
        $report.Unexpected | Should -Be 1
        $report.Error | Should -Be 1
    }

    It 'geeft <Expected> procent bij <State>' -ForEach @(
        @{ State = @('Compliant', 'Compliant'); Expected = 100 }
        @{ State = @('Drifted', 'Missing'); Expected = 0 }
        @{ State = @('Compliant', 'Drifted', 'Missing', 'Unexpected'); Expected = 25 }
        @{ State = @('Compliant', 'Drifted', 'Drifted'); Expected = 33.33 }
        @{ State = @('Compliant', 'Drifted', 'Error', 'Error'); Expected = 50 }
    ) {
        $report = Get-ConfigDriftReport -Finding (New-TestFinding -State $State)

        $report.CompliancePercentage | Should -Be $Expected
    }

    It 'laat het percentage leeg als er enkel Errors zijn, en geeft dus geen 0 of 100' {
        $report = Get-ConfigDriftReport -Finding (New-TestFinding -State 'Error', 'Error')

        $null -eq $report.CompliancePercentage | Should -BeTrue
        $report.Error | Should -Be 2
    }

    It 'splitst uit per server' {
        $findings = @(
            New-TestFinding -ComputerName 'web1' -State 'Compliant', 'Drifted'
            New-TestFinding -ComputerName 'web2' -State 'Error'
        )

        $rows = (Get-ConfigDriftReport -Finding $findings).ByComputer

        $rows.ComputerName | Should -Be @('web1', 'web2')
        $rows[0].CompliancePercentage | Should -Be 50
        $rows[1].Error | Should -Be 1
        $null -eq $rows[1].CompliancePercentage | Should -BeTrue
    }

    It 'splitst uit per soort instelling' {
        $findings = @(
            New-TestFinding -Type 'Registry' -State 'Compliant'
            New-TestFinding -Type 'Service' -State 'Drifted', 'Missing'
        )

        $rows = (Get-ConfigDriftReport -Finding $findings).ByType

        $rows.Type | Should -Be @('Registry', 'Service')
        $rows[0].CompliancePercentage | Should -Be 100
        $rows[1].Total | Should -Be 2
    }

    It 'geeft via de pijplijn hetzelfde als via de parameter' {
        $findings = New-TestFinding -State 'Compliant', 'Drifted', 'Error'

        $viaPipeline = $findings | Get-ConfigDriftReport

        @($viaPipeline) | Should -HaveCount 1
        $viaPipeline.Total | Should -Be 3
        $viaPipeline.CompliancePercentage | Should -Be 50
    }

    It 'werkt ook zonder bevindingen' {
        $report = Get-ConfigDriftReport -Finding @()

        $report.Total | Should -Be 0
        $null -eq $report.CompliancePercentage | Should -BeTrue
        $report.ByComputer | Should -HaveCount 0
    }
}
