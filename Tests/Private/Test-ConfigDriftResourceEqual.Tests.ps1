BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force
}

Describe 'Test-ConfigDriftResourceEqual' {
    It 'geeft <Expected> bij <Case>' -ForEach @(
        @{ Case = 'dezelfde velden in een andere volgorde'; Expected = $true
            First = [ordered]@{ Name = 'W3SVC'; Status = 'Running' }
            Second = [ordered]@{ Status = 'Running'; Name = 'W3SVC' }
        }
        @{ Case = 'een andere waarde'; Expected = $false
            First = @{ Name = 'W3SVC'; Status = 'Running' }; Second = @{ Name = 'W3SVC'; Status = 'Stopped' }
        }
        @{ Case = 'een extra veld'; Expected = $false
            First = @{ Name = 'W3SVC' }; Second = @{ Name = 'W3SVC'; Severity = 'High' }
        }
        @{ Case = 'een andere lijst in DependsOn'; Expected = $false
            First = @{ Name = 'W3SVC'; DependsOn = @('Software:git') }
            Second = @{ Name = 'W3SVC'; DependsOn = @('Software:7zip') }
        }
        @{ Case = 'een verschil in hoofdletters'; Expected = $false
            First = @{ Name = 'Environment'; Value = 'Prod' }; Second = @{ Name = 'Environment'; Value = 'prod' }
        }
    ) {
        $scopeParameters = @{ First = $First; Second = $Second }
        $isEqual = InModuleScope -ModuleName 'ConfigDrift' -Parameters $scopeParameters -ScriptBlock {
            param($First, $Second)
            Test-ConfigDriftResourceEqual -ReferenceResource $First -DifferenceResource $Second
        }

        $isEqual | Should -Be $Expected
    }
}
