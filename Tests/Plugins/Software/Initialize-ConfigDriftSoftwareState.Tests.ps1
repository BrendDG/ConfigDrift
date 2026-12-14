BeforeAll {
    $modulePath = Join-Path -Path $PSScriptRoot -ChildPath '..\..\..\ConfigDrift'
    Import-Module -Name $modulePath -Force

    function Invoke-TestBootstrap {
        param([switch]$WhatIf)
        InModuleScope -ModuleName 'ConfigDrift' -Parameters @{ IsWhatIf = $WhatIf.IsPresent } -ScriptBlock {
            param($IsWhatIf)
            Initialize-ConfigDriftSoftwareState -WhatIf:$IsWhatIf
        }
    }
}

Describe 'Initialize-ConfigDriftSoftwareState' {
    # Niets wordt echt gedownload of uitgevoerd: de download en de uitvoering zijn nagebootst.
    BeforeEach {
        $script:installed = $false
        Mock -CommandName 'Test-Path' -ModuleName 'ConfigDrift' -MockWith { $script:installed }
        Mock -CommandName 'Set-ExecutionPolicy' -ModuleName 'ConfigDrift'
        Mock -CommandName 'Invoke-RestMethod' -ModuleName 'ConfigDrift' -MockWith { '# installatiescript' }
        Mock -CommandName 'Invoke-Expression' -ModuleName 'ConfigDrift' -MockWith { $script:installed = $true }
    }

    It 'doet niets als Chocolatey er al staat, zoals op web1' {
        $script:installed = $true

        $result = Invoke-TestBootstrap

        $result.Installed | Should -BeTrue
        $result.Changed | Should -BeFalse
        Should -Invoke -CommandName 'Invoke-RestMethod' -ModuleName 'ConfigDrift' -Times 0 -Exactly
    }

    It 'installeert Chocolatey via het officiële script als het ontbreekt, zoals op web2 en file1' {
        $result = Invoke-TestBootstrap

        $result.Installed | Should -BeTrue
        $result.Changed | Should -BeTrue
        Should -Invoke -CommandName 'Invoke-RestMethod' -ModuleName 'ConfigDrift' -Times 1 -Exactly -ParameterFilter {
            $Uri -eq 'https://community.chocolatey.org/install.ps1'
        }
        Should -Invoke -CommandName 'Set-ExecutionPolicy' -ModuleName 'ConfigDrift' -Times 1 -Exactly -ParameterFilter {
            $Scope -eq 'Process'
        }
    }

    It 'installeert niets met -WhatIf' {
        $result = Invoke-TestBootstrap -WhatIf

        $result.Changed | Should -BeFalse
        Should -Invoke -CommandName 'Invoke-RestMethod' -ModuleName 'ConfigDrift' -Times 0 -Exactly
        Should -Invoke -CommandName 'Invoke-Expression' -ModuleName 'ConfigDrift' -Times 0 -Exactly
    }

    It 'geeft een mislukte download terug als data' {
        Mock -CommandName 'Invoke-RestMethod' -ModuleName 'ConfigDrift' -MockWith { throw 'Geen internet' }

        $result = Invoke-TestBootstrap

        $result.Installed | Should -BeFalse
        $result.Error | Should -Be 'Geen internet'
    }

    It 'meldt het als de installatie afloopt zonder choco.exe' {
        Mock -CommandName 'Invoke-Expression' -ModuleName 'ConfigDrift'

        $result = Invoke-TestBootstrap

        $result.Installed | Should -BeFalse
        $result.Error | Should -BeLike '*choco.exe bestaat niet*'
    }
}
