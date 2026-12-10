BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force
}

Describe 'Split-ConfigDriftKey' {
    It 'splitst <Key> op de eerste dubbele punt' -ForEach @(
        @{ Key = 'Service:W3SVC'; Type = 'Service'; Id = 'W3SVC' }
        @{ Key = 'Registry:HKLM:\SOFTWARE\Contoso'; Type = 'Registry'; Id = 'HKLM:\SOFTWARE\Contoso' }
        @{ Key = 'Registry:HKLM:\A:B\Naam'; Type = 'Registry'; Id = 'HKLM:\A:B\Naam' }
    ) {
        $keyParts = InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ Key = $Key } -ScriptBlock {
            param($Key)
            Split-ConfigDriftKey -Key $Key
        }

        $keyParts.Type | Should -Be $Type
        $keyParts.Id | Should -Be $Id
    }

    It 'geeft niets terug voor de ongeldige sleutel "<Key>"' -ForEach @(
        @{ Key = '' }
        @{ Key = 'W3SVC' }
        @{ Key = 'Service:' }
        @{ Key = ':W3SVC' }
        @{ Key = 'Service: W3SVC' }
    ) {
        $keyParts = InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ Key = $Key } -ScriptBlock {
            param($Key)
            Split-ConfigDriftKey -Key $Key
        }

        $keyParts | Should -BeNullOrEmpty
    }
}
