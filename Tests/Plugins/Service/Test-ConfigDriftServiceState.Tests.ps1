BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    # Eén bevinding: de gewenste service tegenover het nagebootste antwoord van de server.
    function Get-TestFinding {
        param([hashtable]$Desired = @{}, [hashtable]$Actual = @{}, [hashtable]$Comparison = @{})

        $properties = @{ Name = 'W32Time'; Status = 'Running'; StartType = 'Automatic' }
        foreach ($field in $Desired.Keys) {
            $properties[$field] = $Desired[$field]
        }
        $answer = @{
            Key = 'Service:W32Time'; Exists = $true; Name = 'W32Time'
            Status = 'Running'; StartType = 'Automatic'; Error = $null
        }
        foreach ($field in $Actual.Keys) {
            $answer[$field] = $Actual[$field]
        }

        $testParameters = @{
            ComputerName = 'web1'
            DesiredState = @([pscustomobject]@{ Key = 'Service:W32Time'; Properties = $properties })
            ActualState  = @([pscustomobject]$answer)
            Comparison   = $Comparison
        }
        InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ TestParameters = $testParameters } -ScriptBlock {
            param($TestParameters)
            Test-ConfigDriftServiceState @TestParameters
        }
    }
}

Describe 'Test-ConfigDriftServiceState' {
    It 'geeft Compliant als status en opstarttype kloppen' {
        $finding = Get-TestFinding

        $finding.State | Should -Be 'Compliant'
        $finding.Type | Should -Be 'Service'
        $finding.Id | Should -Be 'W32Time'
    }

    It 'geeft Drifted met ernst Medium als de service bestaat maar gestopt is' {
        $finding = Get-TestFinding -Actual @{ Status = 'Stopped' }

        $finding.State | Should -Be 'Drifted'
        $finding.Severity | Should -Be 'Medium'
        $finding.Difference | Should -Be 'Status is Stopped, verwacht Running.'
    }

    It 'geeft Drifted bij een verkeerd opstarttype' {
        $finding = Get-TestFinding -Actual @{ StartType = 'Manual' }

        $finding.State | Should -Be 'Drifted'
        $finding.Difference | Should -Be 'Opstarttype is Manual, verwacht Automatic.'
    }

    It 'beschrijft beide verschillen als status en opstarttype afwijken' {
        $finding = Get-TestFinding -Actual @{ Status = 'Stopped'; StartType = 'Disabled' }

        $expected = 'Status is Stopped, verwacht Running. Opstarttype is Disabled, verwacht Automatic.'
        $finding.Difference | Should -Be $expected
    }

    It 'geeft Missing met ernst High als de service niet bestaat' {
        $finding = Get-TestFinding -Actual @{ Exists = $false; Status = $null; StartType = $null }

        $finding.State | Should -Be 'Missing'
        $finding.Severity | Should -Be 'High'
    }

    It 'geeft Error bij een leesfout' {
        $finding = Get-TestFinding -Actual @{ Exists = $false; Error = 'Toegang geweigerd' }

        $finding.State | Should -Be 'Error'
        $finding.Severity | Should -Be 'High'
    }

    It 'neemt de Severity uit de configuratie over' {
        $finding = Get-TestFinding -Desired @{ Severity = 'Critical' } -Actual @{ Status = 'Stopped' }

        $finding.Severity | Should -Be 'Critical'
    }

    It 'vergelijkt enkel wat de configuratie opgeeft' {
        $properties = @{ Name = 'W32Time'; Status = 'Running' }
        $finding = Get-TestFinding -Desired @{ StartType = $null } -Actual @{ StartType = 'Manual' }
        $finding.State | Should -Be 'Drifted'

        $testParameters = @{
            ComputerName = 'web1'
            DesiredState = @([pscustomobject]@{ Key = 'Service:W32Time'; Properties = $properties })
            ActualState  = @([pscustomobject]@{
                Key = 'Service:W32Time'; Exists = $true; Status = 'Running'; StartType = 'Manual'; Error = $null
            })
        }
        $onlyStatus = InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ P = $testParameters } -ScriptBlock {
            param($P)
            Test-ConfigDriftServiceState @P
        }
        $onlyStatus.State | Should -Be 'Compliant'
    }
}
