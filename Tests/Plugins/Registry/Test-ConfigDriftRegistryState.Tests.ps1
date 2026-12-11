BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    # Maakt één bevinding: de gewenste velden tegenover het nagebootste antwoord van de server.
    function Get-TestFinding {
        param([hashtable]$Desired = @{}, [hashtable]$Actual = @{}, [switch]$WithoutAnswer)

        $properties = @{
            Path = 'HKLM:\SOFTWARE\Contoso'; Name = 'Environment'; Value = 'Prod'; ValueType = 'String'
        }
        foreach ($field in $Desired.Keys) {
            $properties[$field] = $Desired[$field]
        }
        $answer = @{ Key = 'Registry:Sleutel'; Exists = $true; Value = 'Prod'; ValueType = 'String'; Error = $null }
        foreach ($field in $Actual.Keys) {
            $answer[$field] = $Actual[$field]
        }
        $setting = [pscustomobject]@{
            Key = 'Registry:Sleutel'; Type = 'Registry'; Id = 'Sleutel'; Properties = $properties
        }

        $testParameters = @{
            ComputerName = 'web1'
            DesiredState = @($setting)
            ActualState  = @(if (-not $WithoutAnswer) { [pscustomobject]$answer })
        }
        InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ TestParameters = $testParameters } -ScriptBlock {
            param($TestParameters)
            Test-ConfigDriftRegistryState @TestParameters
        }
    }
}

Describe 'Test-ConfigDriftRegistryState' {
    It 'geeft Compliant als de waarde klopt' {
        $finding = Get-TestFinding

        $finding.State | Should -Be 'Compliant'
        $finding.Severity | Should -Be 'Low'
    }

    It 'geeft Drifted bij <Case>' -ForEach @(
        @{ Case = 'een andere waarde'; Desired = @{}; Actual = @{ Value = 'Test' }
            Text = "Waarde is 'Test', verwacht 'Prod'."
        }
        @{ Case = 'andere hoofdletters'; Desired = @{}; Actual = @{ Value = 'PROD' }
            Text = "Waarde is 'PROD', verwacht 'Prod'."
        }
        @{ Case = 'een ander type'; Desired = @{ Value = 1; ValueType = 'DWord' }; Actual = @{ Value = '1' }
            Text = 'Type is String, verwacht DWord.'
        }
        @{ Case = 'een andere lijst'; Desired = @{ Value = @('a', 'b'); ValueType = 'MultiString' }
            Actual = @{ Value = @('a', 'c'); ValueType = 'MultiString' }
            Text = "Waarde is 'a, c', verwacht 'a, b'."
        }
        @{ Case = 'een langere lijst'; Desired = @{ Value = @('a'); ValueType = 'MultiString' }
            Actual = @{ Value = @('a', 'b'); ValueType = 'MultiString' }
            Text = "Waarde is 'a, b', verwacht 'a'."
        }
    ) {
        $finding = Get-TestFinding -Desired $Desired -Actual $Actual

        $finding.State | Should -Be 'Drifted'
        $finding.Severity | Should -Be 'Medium'
        $finding.Difference | Should -Be $Text
    }

    It 'geeft Compliant bij een gelijke lijst' {
        $value = @{ Value = @('a', 'b'); ValueType = 'MultiString' }

        (Get-TestFinding -Desired $value -Actual $value).State | Should -Be 'Compliant'
    }

    It 'geeft Missing als de waarde ontbreekt' {
        $finding = Get-TestFinding -Actual @{ Exists = $false; Value = $null; ValueType = $null }

        $finding.State | Should -Be 'Missing'
        $finding.Severity | Should -Be 'Medium'
        $finding.ActualValue | Should -BeNullOrEmpty
        $finding.Difference | Should -BeLike '*ontbreekt*Prod*'
    }

    It 'geeft Error bij een leesfout' {
        $finding = Get-TestFinding -Actual @{ Exists = $false; Error = 'Toegang geweigerd' }

        $finding.State | Should -Be 'Error'
        $finding.Severity | Should -Be 'High'
        $finding.Difference | Should -BeLike '*Toegang geweigerd*'
    }

    It 'geeft Error als de server niets antwoordde' {
        (Get-TestFinding -WithoutAnswer).State | Should -Be 'Error'
    }

    It 'neemt de Severity uit de configuratie over bij een afwijking' {
        $finding = Get-TestFinding -Desired @{ Severity = 'Critical' } -Actual @{ Value = 'Test' }

        $finding.Severity | Should -Be 'Critical'
    }

    It 'vult alle velden van de bevinding in' {
        $finding = Get-TestFinding -Actual @{ Value = 'Test' }

        $finding.PSObject.Properties.Name | Should -Be @(
            'ComputerName', 'Type', 'Id', 'State', 'Severity', 'DesiredValue', 'ActualValue',
            'Difference', 'Protected', 'Timestamp'
        )
        $finding.ComputerName | Should -Be 'web1'
        $finding.Type | Should -Be 'Registry'
        $finding.Id | Should -Be 'Sleutel'
        $finding.DesiredValue.Path | Should -Be 'HKLM:\SOFTWARE\Contoso'
        $finding.DesiredValue.Value | Should -Be 'Prod'
        $finding.ActualValue.Value | Should -Be 'Test'
        $finding.Protected | Should -BeFalse
        $finding.Timestamp | Should -BeOfType [datetime]
    }
}
