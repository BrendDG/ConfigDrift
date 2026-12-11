BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force
}

Describe 'Get-ConfigDriftDefaultSeverity' {
    # De volledige tabel uit CLAUDE.md, met daaronder de gevallen die voor elk type gelden.
    It '<Type> met <State> geeft <Expected>' -ForEach @(
        @{ Type = 'Service'; State = 'Missing'; Expected = 'High' }
        @{ Type = 'Service'; State = 'Drifted'; Expected = 'Medium' }
        @{ Type = 'Service'; State = 'Unexpected'; Expected = 'Low' }
        @{ Type = 'Registry'; State = 'Missing'; Expected = 'Medium' }
        @{ Type = 'Registry'; State = 'Drifted'; Expected = 'Medium' }
        @{ Type = 'Registry'; State = 'Unexpected'; Expected = 'Low' }
        @{ Type = 'Firewall'; State = 'Missing'; Expected = 'Medium' }
        @{ Type = 'Firewall'; State = 'Drifted'; Expected = 'Medium' }
        @{ Type = 'Firewall'; State = 'Unexpected'; Expected = 'High' }
        @{ Type = 'Software'; State = 'Missing'; Expected = 'Medium' }
        @{ Type = 'Software'; State = 'Drifted'; Expected = 'Low' }
        @{ Type = 'Software'; State = 'Unexpected'; Expected = 'Low' }
        @{ Type = 'Service'; State = 'Error'; Expected = 'High' }
        @{ Type = 'Service'; State = 'Compliant'; Expected = 'Low' }
        @{ Type = 'Onbekend'; State = 'Missing'; Expected = 'Medium' }
        @{ Type = 'Onbekend'; State = 'Error'; Expected = 'High' }
    ) {
        $scopeParameters = @{ Type = $Type; State = $State }
        $severity = InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
            param($Type, $State)
            Get-ConfigDriftDefaultSeverity -Type $Type -State $State
        }

        $severity | Should -Be $Expected
    }
}
