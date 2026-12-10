BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force
}

Describe 'Get-ConfigDriftResourceKey' {
    It 'geeft <Expected>' -ForEach @(
        @{ Type = 'Service'; Resource = @{ Name = 'W3SVC' }; Expected = 'Service:W3SVC' }
        @{ Type = 'Service'; Resource = @{ Id = 'eigen'; Name = 'W3SVC' }; Expected = 'Service:eigen' }
        @{ Type = 'Registry'; Resource = @{ Path = 'HKLM:\SOFTWARE\Contoso'; Name = 'Environment' }
            Expected = 'Registry:HKLM:\SOFTWARE\Contoso\Environment'
        }
        @{ Type = 'Registry'; Resource = @{ Path = 'HKLM:\SOFTWARE\Contoso\'; Name = 'Versie' }
            Expected = 'Registry:HKLM:\SOFTWARE\Contoso\Versie'
        }
    ) {
        $scopeParameters = @{ Type = $Type; Resource = $Resource }
        $key = InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
            param($Type, $Resource)
            Get-ConfigDriftResourceKey -Type $Type -Resource $Resource
        }

        $key | Should -Be $Expected
    }
}
