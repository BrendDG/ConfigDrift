BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force
}

Describe 'Test-ConfigDriftHighImpact' {
    It 'vraagt bevestiging bij <Severity>: <Expected>' -ForEach @(
        @{ Severity = 'Critical'; Expected = $true }
        @{ Severity = 'High'; Expected = $true }
        @{ Severity = 'Medium'; Expected = $false }
        @{ Severity = 'Low'; Expected = $false }
    ) {
        InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ Severity = $Severity } -ScriptBlock {
            param($Severity)
            Test-ConfigDriftHighImpact -Severity $Severity
        } | Should -Be $Expected
    }
}
