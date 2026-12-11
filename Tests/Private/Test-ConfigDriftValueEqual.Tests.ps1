BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force
}

Describe 'Test-ConfigDriftValueEqual' {
    It 'geeft <Expected> bij <Case>' -ForEach @(
        @{ Case = 'dezelfde tekst'; Desired = 'Prod'; Actual = 'Prod'; Expected = $true }
        @{ Case = 'andere tekst'; Desired = 'Prod'; Actual = 'Test'; Expected = $false }
        @{ Case = 'andere hoofdletters'; Desired = 'Prod'; Actual = 'PROD'; Expected = $true }
        @{ Case = 'een getal en dezelfde tekst'; Desired = 80; Actual = '80'; Expected = $true }
        @{ Case = 'waar tegenover de tekst False'; Desired = $true; Actual = 'False'; Expected = $false }
        @{ Case = 'twee keer niets'; Desired = $null; Actual = $null; Expected = $true }
        @{ Case = 'een waarde tegenover niets'; Desired = 'Prod'; Actual = $null; Expected = $false }
        @{ Case = 'gelijke lijsten'; Desired = @('a', 'b'); Actual = @('a', 'b'); Expected = $true }
        @{ Case = 'lijsten in een andere volgorde'; Desired = @('a', 'b'); Actual = @('b', 'a'); Expected = $false }
        @{ Case = 'een langere lijst'; Desired = @('a'); Actual = @('a', 'b'); Expected = $false }
        @{ Case = 'twee lege lijsten'; Desired = @(); Actual = @(); Expected = $true }
    ) {
        $scopeParameters = @{ Desired = $Desired; Actual = $Actual }
        $isEqual = InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
            param($Desired, $Actual)
            Test-ConfigDriftValueEqual -DesiredValue $Desired -ActualValue $Actual
        }

        $isEqual | Should -Be $Expected
    }

    It 'maakt met -CaseSensitive wel onderscheid in hoofdletters' {
        InModuleScope -ModuleName 'ConfigDrift' -ScriptBlock {
            Test-ConfigDriftValueEqual -DesiredValue 'Prod' -ActualValue 'PROD' -CaseSensitive
        } | Should -BeFalse
    }
}
